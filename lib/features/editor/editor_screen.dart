import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cheesemoment_wedding/core/constants/filter_constants.dart';
import 'package:cheesemoment_wedding/core/theme/app_theme.dart';
import 'package:cheesemoment_wedding/data/models/adjustment_params.dart';
import 'package:cheesemoment_wedding/data/models/filter_model.dart';
import 'package:cheesemoment_wedding/engine/processing/lut_cache.dart';
import 'package:cheesemoment_wedding/engine/shader/lut_shader_manager.dart';
import 'package:cheesemoment_wedding/engine/shader/shader_painter.dart';
import 'package:cheesemoment_wedding/features/editor/widgets/adjustment_slider.dart';
import 'package:cheesemoment_wedding/features/filter_compare/widgets/filter_thumbnail.dart';
import 'package:cheesemoment_wedding/data/models/edit_history_entry.dart';
import 'package:cheesemoment_wedding/engine/processing/cpu_filter_processor.dart';
import 'package:cheesemoment_wedding/features/export/export_controller.dart';
import 'package:cheesemoment_wedding/providers/filter_providers.dart';

/// Undo/Redo snapshot of the editing state.
class _EditSnapshot {
  final AdjustmentParams adjustments;
  final double intensity;
  final double grainAmount;
  final double grainSize;
  final double grainRoughness;

  const _EditSnapshot({
    required this.adjustments,
    required this.intensity,
    required this.grainAmount,
    required this.grainSize,
    required this.grainRoughness,
  });
}

class EditorScreen extends ConsumerStatefulWidget {
  const EditorScreen({
    super.key,
    required this.imageBytes,
    required this.uiImage,
    this.selectedFilter,
    this.filterIntensity = 1.0,
    this.initialAdjustments,
    this.initialGrainAmount,
    this.initialGrainSize,
    this.initialGrainRoughness,
  });

  final Uint8List imageBytes;
  final ui.Image uiImage;
  final FilterModel? selectedFilter;
  final double filterIntensity;
  final AdjustmentParams? initialAdjustments;
  final double? initialGrainAmount;
  final double? initialGrainSize;
  final double? initialGrainRoughness;

  @override
  ConsumerState<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends ConsumerState<EditorScreen> {
  late AdjustmentParams _adjustments;
  late double _intensity;
  late FilterModel? _selectedFilter;
  bool _showOriginal = false;
  bool _isExporting = false;
  LutShaderManager? _shaderManager;
  int _selectedTab = 1; // 0 = filter, 1 = adjustments
  late LutCache _lutCache;

  // Grain state (separate from AdjustmentParams, initialized from filter)
  double _grainAmount = 0.0;
  double _grainSize = 25.0;
  double _grainRoughness = 50.0;

  static const _thumbnailMap = {
    '물들다': 'muldeulda',
    '날리다': 'nallida',
    '스치다': 'seuchida',
    '피어나다': 'pieonada',
    '머물다': 'meomulda',
  };

  // HSL sub-tab: 0=Hue, 1=Saturation, 2=Luminance
  int _hslSubTab = 0;
  // Color grading sub-tab: 0=Shadows, 1=Midtones, 2=Highlights
  int _cgSubTab = 0;

  // Section expand states
  bool _lightExpanded = true;
  bool _hslExpanded = false;
  bool _cgExpanded = false;
  bool _effectsExpanded = false;
  bool _grainExpanded = false;

  // Undo/Redo
  final List<_EditSnapshot> _history = [];
  int _historyIndex = -1;
  static const int _maxHistory = 30;
  Timer? _debounceTimer;

  bool get _canUndo => _historyIndex > 0;
  bool get _canRedo => _historyIndex < _history.length - 1;

  static const List<String> _hslColorNames = [
    'Red', 'Orange', 'Yellow', 'Green', 'Aqua', 'Blue', 'Purple', 'Magenta',
  ];

  static const List<Color> _hslColorDots = [
    Color(0xFFE53935), Color(0xFFFF9800), Color(0xFFFFEB3B), Color(0xFF4CAF50),
    Color(0xFF00BCD4), Color(0xFF2196F3), Color(0xFF9C27B0), Color(0xFFE91E63),
  ];

  @override
  void initState() {
    super.initState();
    _adjustments = widget.initialAdjustments ?? const AdjustmentParams();
    _intensity = widget.filterIntensity;
    _selectedFilter = widget.selectedFilter;
    _lutCache = ref.read(lutCacheProvider);

    // Initialize grain from restored state or filter defaults
    _grainAmount = widget.initialGrainAmount ?? _selectedFilter?.grainAmount ?? 0.0;
    _grainSize = widget.initialGrainSize ?? _selectedFilter?.grainSize ?? 25.0;
    _grainRoughness = widget.initialGrainRoughness ?? _selectedFilter?.grainFrequency ?? 50.0;

    _initShader();
    _history.add(_EditSnapshot(
      adjustments: _adjustments,
      intensity: _intensity,
      grainAmount: _grainAmount,
      grainSize: _grainSize,
      grainRoughness: _grainRoughness,
    ));
    _historyIndex = 0;
  }

  Future<void> _initShader() async {
    _shaderManager = LutShaderManager();
    await _shaderManager!.load();
    if (_selectedFilter != null) {
      await _lutCache.load(_selectedFilter!.lutAssetPath);
    }

    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _shaderManager?.dispose();
    _lutCache.clear();
    super.dispose();
  }

  // ===========================================================================
  // Undo / Redo
  // ===========================================================================

  void _pushSnapshot() {
    _debounceTimer?.cancel();
    _debounceTimer = Timer(const Duration(milliseconds: 300), () {
      if (!mounted) return;
      final snap = _EditSnapshot(
        adjustments: _adjustments,
        intensity: _intensity,
        grainAmount: _grainAmount,
        grainSize: _grainSize,
        grainRoughness: _grainRoughness,
      );
      if (_historyIndex < _history.length - 1) {
        _history.removeRange(_historyIndex + 1, _history.length);
      }
      _history.add(snap);
      if (_history.length > _maxHistory) {
        _history.removeAt(0);
      }
      _historyIndex = _history.length - 1;
      if (mounted) setState(() {});
    });
  }

  void _undo() {
    if (!_canUndo) return;
    HapticFeedback.lightImpact();
    setState(() {
      _historyIndex--;
      final snap = _history[_historyIndex];
      _adjustments = snap.adjustments;
      _intensity = snap.intensity;
      _grainAmount = snap.grainAmount;
      _grainSize = snap.grainSize;
      _grainRoughness = snap.grainRoughness;
    });
  }

  void _redo() {
    if (!_canRedo) return;
    HapticFeedback.lightImpact();
    setState(() {
      _historyIndex++;
      final snap = _history[_historyIndex];
      _adjustments = snap.adjustments;
      _intensity = snap.intensity;
      _grainAmount = snap.grainAmount;
      _grainSize = snap.grainSize;
      _grainRoughness = snap.grainRoughness;
    });
  }

  // ===========================================================================
  // Build
  // ===========================================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        backgroundColor: AppTheme.background,
        elevation: 0,
        leading: IconButton(
          icon: SvgPicture.asset(
            'assets/img/ic_appbar_back.svg',
            width: 34,
            height: 34,
          ),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: Icon(
                Icons.undo_rounded,
                color: _canUndo ? AppTheme.textPrimary : AppTheme.textSecondary.withValues(alpha: 0.3),
                size: 22,
              ),
              onPressed: _canUndo ? _undo : null,
            ),
            IconButton(
              icon: Icon(
                Icons.redo_rounded,
                color: _canRedo ? AppTheme.textPrimary : AppTheme.textSecondary.withValues(alpha: 0.3),
                size: 22,
              ),
              onPressed: _canRedo ? _redo : null,
            ),
          ],
        ),
        centerTitle: true,
        actions: [
          if (kDebugMode)
            IconButton(
              icon: const Icon(Icons.save_as_rounded, color: Colors.orange, size: 22),
              onPressed: _saveAsFilter,
              tooltip: 'Save as Filter',
            ),
          if (kDebugMode)
            IconButton(
              icon: const Icon(Icons.add_photo_alternate_rounded, color: AppTheme.accent2, size: 22),
              onPressed: _saveAsNewFilter,
              tooltip: '새 필터 저장',
            ),
          if (_isExporting)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(
                width: 20, height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent1),
              ),
            )
          else
            IconButton(
              icon: const Icon(Icons.save_rounded, color: AppTheme.accent1),
              onPressed: _exportImage,
              tooltip: '\uc800\uc7a5',
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: GestureDetector(
              onLongPressStart: (_) => setState(() => _showOriginal = true),
              onLongPressEnd: (_) => setState(() => _showOriginal = false),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      InteractiveViewer(
                        minScale: 1.0,
                        maxScale: 5.0,
                        child: _buildPreview(),
                      ),
                      if (_showOriginal)
                        Positioned(
                          top: 12, left: 0, right: 0,
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.5),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: const Text(
                                '\uc6d0\ubcf8',
                                style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          _buildTabSelector(),
          Expanded(
            flex: 0,
            child: SizedBox(
              height: MediaQuery.of(context).size.height * 0.38,
              child: _selectedTab == 0 ? _buildFilterTab() : _buildAdjustmentSection(),
            ),
          ),
          SizedBox(height: MediaQuery.of(context).padding.bottom + 4),
        ],
      ),
    );
  }

  Widget _buildPreview() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final imageAspect = widget.uiImage.width / widget.uiImage.height;
        final containerAspect = constraints.maxWidth / constraints.maxHeight;

        double renderWidth, renderHeight;
        if (imageAspect > containerAspect) {
          renderWidth = constraints.maxWidth;
          renderHeight = constraints.maxWidth / imageAspect;
        } else {
          renderHeight = constraints.maxHeight;
          renderWidth = constraints.maxHeight * imageAspect;
        }

        if (_showOriginal) {
          return Center(
            child: SizedBox(
              width: renderWidth, height: renderHeight,
              child: Image.memory(widget.imageBytes, fit: BoxFit.contain),
            ),
          );
        }

        if (_shaderManager != null && _shaderManager!.isLoaded) {
          final size = Size(renderWidth, renderHeight);

          LutCacheEntry? lutEntry;
          if (_selectedFilter != null) {
            lutEntry = _lutCache.get(_selectedFilter!.lutAssetPath);
          }

          _shaderManager!.configure(
            size: size,
            strength: _selectedFilter != null ? _intensity : 0.0,
            adjustments: _adjustments,
            inputImage: widget.uiImage,
            lutTexture: lutEntry?.texture,
            lutSize: lutEntry?.size ?? 0,
            grainAmount: _grainAmount,
            grainSize: _grainSize,
            grainFrequency: _grainRoughness,
            originalWidth: widget.uiImage.width.toDouble(),
          );

          return Center(
            child: SizedBox(
              width: renderWidth, height: renderHeight,
              child: CustomPaint(
                painter: ShaderPainter(shader: _shaderManager!.shader!),
                size: size,
              ),
            ),
          );
        }

        return Center(
          child: SizedBox(
            width: renderWidth, height: renderHeight,
            child: Image.memory(widget.imageBytes, fit: BoxFit.contain),
          ),
        );
      },
    );
  }

  Widget _buildTabSelector() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          _buildTab('\ud544\ud130', 0),
          const SizedBox(width: 24),
          _buildTab('\ubcf4\uc815', 1),
        ],
      ),
    );
  }

  Widget _buildTab(String label, int index) {
    final isSelected = _selectedTab == index;
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        setState(() => _selectedTab = index);
      },
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
              color: isSelected ? AppTheme.accent1 : AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 2.5,
            width: isSelected ? 24 : 0,
            decoration: BoxDecoration(
              color: AppTheme.accent1,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterTab() {
    final filtersAsync = ref.watch(filtersProvider);

    return Column(
      children: [
        // Filter intensity slider
        if (_selectedFilter != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: AdjustmentSliderWidget(
              icon: Icons.tune_rounded,
              label: '필터',
              value: _intensity * 100,
              min: 0,
              max: 100,
              onChanged: (v) {
                setState(() => _intensity = v / 100);
                _pushSnapshot();
              },
            ),
          ),
        // Filter thumbnails strip
        Expanded(
          child: filtersAsync.when(
            data: (filters) => _buildFilterStrip(filters),
            loading: () => const Center(
              child: CircularProgressIndicator(color: AppTheme.accent1),
            ),
            error: (e, _) => Center(
              child: Text('필터 로드 실패', style: TextStyle(color: AppTheme.textSecondary)),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFilterStrip(List<FilterModel> filters) {
    return ListView.builder(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: filters.length + 1, // +1 for "Original"
      itemBuilder: (context, index) {
        if (index == 0) {
          return FilterThumbnail(
            label: '원본',
            imageBytes: widget.imageBytes,
            isSelected: _selectedFilter == null,
            isOriginal: true,
            onTap: () {
              HapticFeedback.lightImpact();
              setState(() {
                _selectedFilter = null;
                _intensity = 1.0;
                _grainAmount = 0.0;
                _grainSize = 25.0;
                _grainRoughness = 50.0;
              });
              _pushSnapshot();
            },
          );
        }

        final filter = filters[index - 1];
        final assetPath = _sampleAssetPath(filter.name);
        return FilterThumbnail(
          label: filter.name,
          icon: filter.icon,
          imageBytes: widget.imageBytes,
          sampleAssetPath: assetPath,
          isSelected: _selectedFilter?.id == filter.id,
          onTap: () {
            HapticFeedback.lightImpact();
            setState(() {
              _selectedFilter = filter;
              _intensity = filter.defaultIntensity;
              _grainAmount = filter.grainAmount;
              _grainSize = filter.grainSize;
              _grainRoughness = filter.grainFrequency;
              if (filter.filmBlur > 0.0) {
                _adjustments = _adjustments.copyWith(
                  filmBlur: FilterConstants.filmBlurToShader(filter.filmBlur),
                );
              }
            });
            _loadLutForFilter(filter);
            _pushSnapshot();
          },
        );
      },
    );
  }

  Future<void> _loadLutForFilter(FilterModel filter) async {
    if (!_lutCache.has(filter.lutAssetPath)) {
      await _lutCache.load(filter.lutAssetPath);
      if (mounted) setState(() {});
    }
  }

  /// Return asset path for a filter's sample thumbnail, or null if none.
  static String? _sampleAssetPath(String filterName) {
    for (final entry in _thumbnailMap.entries) {
      if (filterName.startsWith(entry.key)) {
        return 'assets/thumbnails/${entry.value}.jpg';
      }
    }
    return null;
  }

  // ===========================================================================
  // Adjustment Section
  // ===========================================================================

  Widget _buildAdjustmentSection() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 4),
          child: Container(
            width: 36, height: 4,
            decoration: BoxDecoration(
              color: AppTheme.textSecondary.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              children: [
                // === Light Section ===
                _buildSectionHeader('Light', _lightExpanded, () {
                  setState(() => _lightExpanded = !_lightExpanded);
                }),
                if (_lightExpanded) _buildLightSliders(),

                // === HSL Section ===
                _buildSectionHeader('HSL', _hslExpanded, () {
                  setState(() => _hslExpanded = !_hslExpanded);
                }),
                if (_hslExpanded) _buildHslPanel(),

                // === Color Grading Section ===
                _buildSectionHeader('Color Grading', _cgExpanded, () {
                  setState(() => _cgExpanded = !_cgExpanded);
                }),
                if (_cgExpanded) _buildColorGradingPanel(),

                // === Effects Section (Soft Focus) ===
                _buildSectionHeader('Effects', _effectsExpanded, () {
                  setState(() => _effectsExpanded = !_effectsExpanded);
                }),
                if (_effectsExpanded) _buildEffectsPanel(),

                // === Grain Section ===
                _buildSectionHeader('Grain', _grainExpanded, () {
                  setState(() => _grainExpanded = !_grainExpanded);
                }),
                if (_grainExpanded) _buildGrainPanel(),

                const SizedBox(height: 8),
                _buildResetButton(),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSectionHeader(String title, bool expanded, VoidCallback onTap) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary.withValues(alpha: 0.7),
                letterSpacing: 0.5,
              ),
            ),
            const Spacer(),
            Icon(
              expanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
              size: 18,
              color: AppTheme.textSecondary.withValues(alpha: 0.5),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLightSliders() {
    return Column(
      children: [
        _slider(Icons.thermostat_rounded, 'Temp',
          FilterConstants.temperatureToUI(_adjustments.temperature), -100, 100,
          (v) => _update((a) => a.copyWith(temperature: FilterConstants.temperatureToShader(v)))),
        _slider(Icons.palette_rounded, 'Tint',
          FilterConstants.tintToUI(_adjustments.tint), -100, 100,
          (v) => _update((a) => a.copyWith(tint: FilterConstants.tintToShader(v)))),
        _slider(Icons.wb_sunny_rounded, 'Exposure',
          FilterConstants.exposureToUI(_adjustments.exposure), -100, 100,
          (v) => _update((a) => a.copyWith(exposure: FilterConstants.exposureToShader(v)))),
        _slider(Icons.contrast_rounded, 'Contrast',
          FilterConstants.contrastToUI(_adjustments.contrast), -100, 100,
          (v) => _update((a) => a.copyWith(contrast: FilterConstants.contrastToShader(v)))),
        _slider(Icons.brightness_high_rounded, 'Highlights',
          FilterConstants.highlightsToUI(_adjustments.highlights), -100, 100,
          (v) => _update((a) => a.copyWith(highlights: FilterConstants.highlightsToShader(v)))),
        _slider(Icons.brightness_low_rounded, 'Shadows',
          FilterConstants.shadowsToUI(_adjustments.shadows), -100, 100,
          (v) => _update((a) => a.copyWith(shadows: FilterConstants.shadowsToShader(v)))),
        _slider(Icons.brightness_7_rounded, 'Whites',
          FilterConstants.whitesToUI(_adjustments.whites), -100, 100,
          (v) => _update((a) => a.copyWith(whites: FilterConstants.whitesToShader(v)))),
        _slider(Icons.brightness_3_rounded, 'Blacks',
          FilterConstants.blacksToUI(_adjustments.blacks), -100, 100,
          (v) => _update((a) => a.copyWith(blacks: FilterConstants.blacksToShader(v)))),
        _slider(Icons.texture_rounded, 'Texture',
          FilterConstants.textureToUI(_adjustments.texture), -100, 100,
          (v) => _update((a) => a.copyWith(texture: FilterConstants.textureToShader(v)))),
        _slider(Icons.blur_on_rounded, 'Clarity',
          FilterConstants.clarityToUI(_adjustments.clarity), -100, 100,
          (v) => _update((a) => a.copyWith(clarity: FilterConstants.clarityToShader(v)))),
        _slider(Icons.cloud_off_rounded, 'Dehaze',
          FilterConstants.dehazeToUI(_adjustments.dehaze), -100, 100,
          (v) => _update((a) => a.copyWith(dehaze: FilterConstants.dehazeToShader(v)))),
        _slider(Icons.color_lens_rounded, 'Vibrance',
          FilterConstants.vibranceToUI(_adjustments.vibrance), -100, 100,
          (v) => _update((a) => a.copyWith(vibrance: FilterConstants.vibranceToShader(v)))),
        _slider(Icons.water_drop_rounded, 'Saturation',
          FilterConstants.saturationToUI(_adjustments.saturation), -100, 100,
          (v) => _update((a) => a.copyWith(saturation: FilterConstants.saturationToShader(v)))),
      ],
    );
  }

  // ===========================================================================
  // HSL Panel
  // ===========================================================================

  Widget _buildHslPanel() {
    return Column(
      children: [
        _buildSubTabs(['Hue', 'Saturation', 'Luminance'], _hslSubTab, (i) {
          setState(() => _hslSubTab = i);
        }),
        const SizedBox(height: 4),
        for (int i = 0; i < 8; i++) _buildHslColorSlider(i),
      ],
    );
  }

  Widget _buildHslColorSlider(int colorIndex) {
    double value;
    switch (_hslSubTab) {
      case 0: value = FilterConstants.hslHueToUI(_adjustments.getHslHue(colorIndex)); break;
      case 1: value = FilterConstants.hslSatToUI(_adjustments.getHslSat(colorIndex)); break;
      case 2: value = FilterConstants.hslLumToUI(_adjustments.getHslLum(colorIndex)); break;
      default: value = 0.0;
    }

    return AdjustmentSliderWidget(
      iconWidget: Container(
        width: 12, height: 12,
        decoration: BoxDecoration(
          color: _hslColorDots[colorIndex],
          shape: BoxShape.circle,
        ),
      ),
      label: _hslColorNames[colorIndex],
      value: value,
      min: -100,
      max: 100,
      onChanged: (v) {
        setState(() {
          switch (_hslSubTab) {
            case 0:
              _adjustments = _adjustments.withHslHue(colorIndex, FilterConstants.hslHueToShader(v));
              break;
            case 1:
              _adjustments = _adjustments.withHslSat(colorIndex, FilterConstants.hslSatToShader(v));
              break;
            case 2:
              _adjustments = _adjustments.withHslLum(colorIndex, FilterConstants.hslLumToShader(v));
              break;
          }
        });
        _pushSnapshot();
      },
    );
  }

  // ===========================================================================
  // Color Grading Panel
  // ===========================================================================

  Widget _buildColorGradingPanel() {
    return Column(
      children: [
        _buildSubTabs(['Shadows', 'Midtones', 'Highlights'], _cgSubTab, (i) {
          setState(() => _cgSubTab = i);
        }),
        const SizedBox(height: 4),
        _buildCgChannelSliders(),
        const SizedBox(height: 4),
        _slider(Icons.balance_rounded, 'Balance',
          FilterConstants.cgBalanceToUI(_adjustments.cgBalance), -100, 100,
          (v) => _update((a) => a.copyWith(cgBalance: FilterConstants.cgBalanceToShader(v)))),
        _slider(Icons.layers_rounded, 'Blending',
          FilterConstants.cgBlendingToUI(_adjustments.cgBlending), 0, 100,
          (v) => _update((a) => a.copyWith(cgBlending: FilterConstants.cgBlendingToShader(v)))),
      ],
    );
  }

  Widget _buildCgChannelSliders() {
    double hue, sat, lum;
    switch (_cgSubTab) {
      case 0: hue = _adjustments.cgShadowHue; sat = _adjustments.cgShadowSat; lum = _adjustments.cgShadowLum;
      case 1: hue = _adjustments.cgMidtoneHue; sat = _adjustments.cgMidtoneSat; lum = _adjustments.cgMidtoneLum;
      case 2: hue = _adjustments.cgHighlightHue; sat = _adjustments.cgHighlightSat; lum = _adjustments.cgHighlightLum;
      default: hue = 0; sat = 0; lum = 0;
    }

    return Column(
      children: [
        _slider(Icons.rotate_right_rounded, 'Hue',
          FilterConstants.cgHueToUI(hue), 0, 360, (v) {
          final shaderVal = FilterConstants.cgHueToShader(v);
          setState(() {
            switch (_cgSubTab) {
              case 0: _adjustments = _adjustments.copyWith(cgShadowHue: shaderVal);
              case 1: _adjustments = _adjustments.copyWith(cgMidtoneHue: shaderVal);
              case 2: _adjustments = _adjustments.copyWith(cgHighlightHue: shaderVal);
            }
          });
          _pushSnapshot();
        }),
        _slider(Icons.water_drop_rounded, 'Saturation',
          FilterConstants.cgSatToUI(sat), 0, 100, (v) {
          final shaderVal = FilterConstants.cgSatToShader(v);
          setState(() {
            switch (_cgSubTab) {
              case 0: _adjustments = _adjustments.copyWith(cgShadowSat: shaderVal);
              case 1: _adjustments = _adjustments.copyWith(cgMidtoneSat: shaderVal);
              case 2: _adjustments = _adjustments.copyWith(cgHighlightSat: shaderVal);
            }
          });
          _pushSnapshot();
        }),
        _slider(Icons.light_mode_rounded, 'Luminance',
          FilterConstants.cgLumToUI(lum), -100, 100, (v) {
          final shaderVal = FilterConstants.cgLumToShader(v);
          setState(() {
            switch (_cgSubTab) {
              case 0: _adjustments = _adjustments.copyWith(cgShadowLum: shaderVal);
              case 1: _adjustments = _adjustments.copyWith(cgMidtoneLum: shaderVal);
              case 2: _adjustments = _adjustments.copyWith(cgHighlightLum: shaderVal);
            }
          });
          _pushSnapshot();
        }),
      ],
    );
  }

  // ===========================================================================
  // Effects Panel (Soft Focus, etc.)
  // ===========================================================================

  Widget _buildEffectsPanel() {
    return Column(
      children: [
        _slider(Icons.blur_on_rounded, '블러',
          FilterConstants.filmBlurToUI(_adjustments.filmBlur), 0, 100,
          (v) => _update((a) => a.copyWith(filmBlur: FilterConstants.filmBlurToShader(v)))),
        _slider(Icons.blur_circular_rounded, 'Soft Focus',
          FilterConstants.softFocusToUI(_adjustments.softFocus), 0, 100,
          (v) => _update((a) => a.copyWith(softFocus: FilterConstants.softFocusToShader(v)))),
      ],
    );
  }

  // ===========================================================================
  // Grain Panel
  // ===========================================================================

  Widget _buildGrainPanel() {
    return Column(
      children: [
        AdjustmentSliderWidget(
          icon: Icons.grain_rounded,
          label: 'Amount',
          value: _grainAmount,
          min: 0,
          max: 100,
          onChanged: (v) {
            setState(() => _grainAmount = v);
            _pushSnapshot();
          },
        ),
        AdjustmentSliderWidget(
          icon: Icons.photo_size_select_large_rounded,
          label: 'Size',
          value: _grainSize,
          min: 0,
          max: 100,
          onChanged: (v) {
            setState(() => _grainSize = v);
            _pushSnapshot();
          },
        ),
        AdjustmentSliderWidget(
          icon: Icons.waves_rounded,
          label: 'Roughness',
          value: _grainRoughness,
          min: 0,
          max: 100,
          onChanged: (v) {
            setState(() => _grainRoughness = v);
            _pushSnapshot();
          },
        ),
      ],
    );
  }

  // ===========================================================================
  // Shared UI Helpers
  // ===========================================================================

  Widget _buildSubTabs(List<String> labels, int selected, ValueChanged<int> onTap) {
    return Row(
      children: List.generate(labels.length, (i) {
        final isSelected = selected == i;
        return Expanded(
          child: GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              onTap(i);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: isSelected ? AppTheme.accent1 : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
              child: Text(
                labels[i],
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                  color: isSelected ? AppTheme.accent1 : AppTheme.textSecondary,
                ),
              ),
            ),
          ),
        );
      }),
    );
  }

  Widget _slider(IconData icon, String label, double value, double min, double max,
      ValueChanged<double> onChanged) {
    return AdjustmentSliderWidget(
      icon: icon,
      label: label,
      value: value,
      min: min,
      max: max,
      onChanged: onChanged,
    );
  }

  void _update(AdjustmentParams Function(AdjustmentParams) updater) {
    setState(() {
      _adjustments = updater(_adjustments);
    });
    _pushSnapshot();
  }

  Widget _buildResetButton() {
    final hasChanges = !_adjustments.isDefault ||
        _grainAmount != (_selectedFilter?.grainAmount ?? 0.0) ||
        _grainSize != (_selectedFilter?.grainSize ?? 25.0) ||
        _grainRoughness != (_selectedFilter?.grainFrequency ?? 50.0);

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: hasChanges ? 1.0 : 0.0,
      child: IgnorePointer(
        ignoring: !hasChanges,
        child: TextButton.icon(
          onPressed: () {
            HapticFeedback.lightImpact();
            setState(() {
              _adjustments = const AdjustmentParams();
              _grainAmount = _selectedFilter?.grainAmount ?? 0.0;
              _grainSize = _selectedFilter?.grainSize ?? 25.0;
              _grainRoughness = _selectedFilter?.grainFrequency ?? 50.0;
            });
            _pushSnapshot();
          },
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Reset'),
          style: TextButton.styleFrom(foregroundColor: AppTheme.warning),
        ),
      ),
    );
  }

  // ===========================================================================
  // Export
  // ===========================================================================

  Future<void> _exportImage() async {
    setState(() => _isExporting = true);

    try {
      LutCacheEntry? lutEntry;
      if (_selectedFilter != null) {
        lutEntry = await _lutCache.load(_selectedFilter!.lutAssetPath);
      }

      if (!mounted) return;

      // Extract raw pixels from ui.Image to avoid JPEG decoder differences
      final rawPixels = await widget.uiImage.toByteData(format: ui.ImageByteFormat.rawRgba);

      final processedBytes = await ExportController.exportImage(
        context: context,
        imageBytes: widget.imageBytes,
        selectedFilter: _selectedFilter,
        lutData: lutEntry?.data,
        lutSize: lutEntry?.size ?? 0,
        intensity: _intensity,
        grainAmount: _grainAmount,
        grainSize: _grainSize,
        grainFrequency: _grainRoughness,
        adjustments: _adjustments,
        originalWidth: widget.uiImage.width,
        rawPixelData: rawPixels?.buffer.asUint8List(),
        pixelWidth: widget.uiImage.width,
        pixelHeight: widget.uiImage.height,
      );

      // Save edit history entry with processed image for thumbnail
      try {
        final repo = ref.read(editHistoryRepositoryProvider);
        final entry = EditHistoryEntry(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          createdAt: DateTime.now(),
          originalImagePath: '', // filled by repo
          thumbnailPath: '', // filled by repo
          filterLutAssetPath: _selectedFilter?.lutAssetPath,
          filterIntensity: _intensity,
          grainAmount: _grainAmount,
          grainSize: _grainSize,
          grainRoughness: _grainRoughness,
          adjustments: _adjustments,
        );
        await repo.save(
          imageBytes: widget.imageBytes,
          entry: entry,
          processedImageBytes: processedBytes,
        );
        ref.read(editHistoryProvider.notifier).refresh();
      } catch (e) {
        debugPrint('Failed to save edit history: $e');
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('\uc0ac\uc9c4\uc774 \uc568\ubc94\uc5d0 \uc800\uc7a5\ub418\uc5c8\uc5b4\uc694! \ud83c\udf38'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('\uc800\uc7a5 \uc2e4\ud328: $e'),
            behavior: SnackBarBehavior.floating,
            backgroundColor: Colors.red.shade400,
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isExporting = false);
      }
    }
  }

  // ===========================================================================
  // Debug: Save as Filter
  // ===========================================================================

  /// Resolves the absolute file path for a filter's .cube file in assets/luts/.
  String _resolveFilterPath(String lutAssetPath) {
    if (lutAssetPath.startsWith('/')) return lutAssetPath;
    const projectRoot = '/Users/maeng_6/project/cheesemoment-wedding';
    return '$projectRoot/$lutAssetPath';
  }

  /// Builds .cube file content with baked LUT data and metadata.
  String _buildCubeContent({
    required String title,
    required String categoryName,
    required List<List<double>> bakedData,
    required int lutSize,
    required double grainAmount,
    required double grainSize,
    required double grainRoughness,
    double filmBlur = 0.0,
    double softFocus = 0.0,
    double defaultIntensity = 0.8,
  }) {
    final buf = StringBuffer();
    buf.writeln('TITLE "$title"');
    buf.writeln('# CATEGORY $categoryName');
    if ((defaultIntensity - 0.8).abs() > 0.01) {
      buf.writeln('# INTENSITY ${(defaultIntensity * 100).round()}');
    }
    buf.writeln('# GRAIN ${grainAmount.round()} ${grainSize.round()} ${grainRoughness.round()}');
    if (filmBlur > 0.001) {
      buf.writeln('# FILMBLUR ${(filmBlur * 100).round()}');
    }
    if (softFocus > 0.001) {
      buf.writeln('# SOFTFOCUS ${(softFocus * 100).round()}');
    }
    buf.writeln('LUT_3D_SIZE $lutSize');
    buf.writeln();
    for (final entry in bakedData) {
      buf.writeln('${entry[0].toStringAsFixed(6)} ${entry[1].toStringAsFixed(6)} ${entry[2].toStringAsFixed(6)}');
    }
    return buf.toString();
  }

  // ===========================================================================
  // Save As Filter — overwrites the current filter's .cube file in assets/luts/
  // ===========================================================================

  Future<void> _saveAsFilter() async {
    if (!kDebugMode) return;

    if (_selectedFilter == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('필터를 먼저 선택해주세요.'), behavior: SnackBarBehavior.floating),
        );
      }
      return;
    }

    if (_adjustments.isDefault && _intensity == 1.0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('변경된 보정값이 없습니다.'), behavior: SnackBarBehavior.floating),
        );
      }
      return;
    }

    try {
      final filter = _selectedFilter!;
      final lutEntry = await _lutCache.load(filter.lutAssetPath);

      final bakedData = CpuFilterProcessor.bakeLut(
        lutData: lutEntry.data,
        lutSize: lutEntry.size,
        adjustments: _adjustments,
        strength: _intensity,
      );

      final cubeContent = _buildCubeContent(
        title: filter.name,
        categoryName: filter.category.name,
        bakedData: bakedData,
        lutSize: lutEntry.size,
        grainAmount: _grainAmount,
        grainSize: _grainSize,
        grainRoughness: _grainRoughness,
        filmBlur: _adjustments.filmBlur,
        softFocus: _adjustments.softFocus,
      );

      // Write to the actual .cube file in assets/luts/
      final savedFilePath = _resolveFilterPath(filter.lutAssetPath);
      await File(savedFilePath).writeAsString(cubeContent);

      // Evict + reload LUT cache so the new data is used immediately
      // Register under both absolute path and asset path for cache hits
      _lutCache.evict(filter.lutAssetPath);
      _lutCache.evict(savedFilePath);
      await _lutCache.load(savedFilePath, aliasPath: filter.lutAssetPath);

      // Refresh filter list
      await ref.read(filtersProvider.notifier).refresh();

      if (!mounted) return;

      setState(() {
        _adjustments = const AdjustmentParams();
        _intensity = 1.0;
      });
      _pushSnapshot();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${filter.name} 필터에 보정값 반영 완료'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('필터 저장 실패: $e'), behavior: SnackBarBehavior.floating, backgroundColor: Colors.red.shade400),
        );
      }
    }
  }

  // ===========================================================================
  // Save as New Filter — creates a new .cube file in assets/luts/
  // ===========================================================================

  /// Generates an identity LUT (input == output) of the given size.
  static List<List<double>> _generateIdentityLut(int lutSize) {
    final maxIdx = lutSize - 1.0;
    return List<List<double>>.generate(lutSize * lutSize * lutSize, (i) {
      final bIdx = i ~/ (lutSize * lutSize);
      final gIdx = (i ~/ lutSize) % lutSize;
      final rIdx = i % lutSize;
      return [rIdx / maxIdx, gIdx / maxIdx, bIdx / maxIdx];
    });
  }

  Future<void> _saveAsNewFilter() async {
    if (!kDebugMode) return;

    final filter = _selectedFilter;
    final defaultName = filter != null ? '${filter.name} Custom' : '새 필터';
    final name = await _showFilterNameDialog(defaultName);
    if (name == null || name.trim().isEmpty) return;

    try {
      // Sanitize filename: keep Korean, alphanumeric, spaces, hyphens
      final sanitized = name
          .replaceAll(RegExp(r'[^\uAC00-\uD7A3a-zA-Z0-9\s_-]'), '')
          .trim()
          .replaceAll(RegExp(r'\s+'), ' ');
      final cubeFileName = '$sanitized.cube';

      const projectRoot = '/Users/maeng_6/project/cheesemoment-wedding';
      final assetFile = File('$projectRoot/assets/luts/$cubeFileName');

      // Check for existing file with same name
      if (assetFile.existsSync()) {
        final result = await _showOverwriteOrNewDialog(name);
        if (result == null) return; // cancelled
        if (result == 'new') {
          return _saveAsNewFilter();
        }
        _lutCache.evict(assetFile.path);
        _lutCache.evict('assets/luts/$cubeFileName');
      }

      // Use existing filter's LUT or identity LUT (for saving from original)
      const int defaultLutSize = 64;
      final List<List<double>> sourceLutData;
      final int lutSize;
      final String categoryName;

      if (filter != null) {
        final lutEntry = await _lutCache.load(filter.lutAssetPath);
        sourceLutData = lutEntry.data;
        lutSize = lutEntry.size;
        categoryName = filter.category.name;
      } else {
        // No filter selected — use identity LUT (adjustments only)
        lutSize = defaultLutSize;
        sourceLutData = _generateIdentityLut(lutSize);
        categoryName = 'standard';
      }

      const double kDefaultIntensity = 0.8;
      final bakedData = CpuFilterProcessor.bakeLut(
        lutData: sourceLutData,
        lutSize: lutSize,
        adjustments: _adjustments,
        strength: filter != null ? _intensity : 1.0,
        defaultIntensity: kDefaultIntensity,
      );

      final cubeContent = _buildCubeContent(
        title: name,
        categoryName: categoryName,
        bakedData: bakedData,
        lutSize: lutSize,
        grainAmount: _grainAmount,
        grainSize: _grainSize,
        grainRoughness: _grainRoughness,
        filmBlur: _adjustments.filmBlur,
        softFocus: _adjustments.softFocus,
        defaultIntensity: kDefaultIntensity,
      );

      await assetFile.writeAsString(cubeContent);

      // Load into cache with absolute path
      await _lutCache.load(assetFile.path);

      // Refresh filter list
      await ref.read(filtersProvider.notifier).refresh();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('새 필터 \'$name\' 저장 완료'),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('필터 저장 실패: $e'), behavior: SnackBarBehavior.floating, backgroundColor: Colors.red.shade400),
        );
      }
    }
  }

  /// Shows a dialog when a filter with the same name already exists.
  /// Returns 'overwrite', 'new', or null (cancelled).
  Future<String?> _showOverwriteOrNewDialog(String filterName) {
    return showDialog<String>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '\'$filterName\' 필터가\n이미 존재합니다',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Colors.black),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, 'overwrite'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.warning,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    elevation: 0,
                  ),
                  child: const Text('덮어쓰기', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx, 'new'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.accent1,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                    elevation: 0,
                  ),
                  child: const Text('새 이름으로 저장', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                ),
              ),
              const SizedBox(height: 8),
              GestureDetector(
                onTap: () => Navigator.pop(ctx, null),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text('취소', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.black)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<String?> _showFilterNameDialog(String defaultName) {
    final controller = TextEditingController(text: defaultName);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: Text(
          '새 필터 이름',
          style: TextStyle(color: AppTheme.textPrimary, fontSize: 17),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          style: TextStyle(color: AppTheme.textPrimary),
          decoration: InputDecoration(
            hintText: '필터 이름을 입력하세요',
            hintStyle: TextStyle(color: AppTheme.textSecondary),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('취소', style: TextStyle(color: AppTheme.textSecondary)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, controller.text),
            child: Text('저장', style: TextStyle(color: AppTheme.accent1)),
          ),
        ],
      ),
    );
  }
}
