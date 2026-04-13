import 'dart:io' show Platform;
import 'dart:isolate';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:gal/gal.dart';
import 'package:image/image.dart' as img;
import 'package:cheesemoment_wedding/core/theme/app_theme.dart';
import 'package:cheesemoment_wedding/core/utils/image_utils.dart';
import 'package:cheesemoment_wedding/data/models/adjustment_params.dart';
import 'package:cheesemoment_wedding/data/models/edit_history_entry.dart';
import 'package:cheesemoment_wedding/data/models/filter_model.dart';
import 'package:cheesemoment_wedding/engine/processing/lut_cache.dart';
import 'package:cheesemoment_wedding/engine/shader/lut_shader_manager.dart';
import 'package:cheesemoment_wedding/engine/shader/shader_painter.dart';
import 'package:cheesemoment_wedding/providers/filter_providers.dart';
import 'package:cheesemoment_wedding/features/filter_compare/widgets/filter_thumbnail.dart';
import 'package:cheesemoment_wedding/features/editor/editor_screen.dart';

/// macOS 디버그 모드에서만 에디터로 이동 가능 (개발 전용).
bool get _isDevMode => kDebugMode && Platform.isMacOS;

/// Instagram-style filter comparison screen.
///
/// Shows a large preview of the selected filter applied to the image,
/// with a horizontal scrollable strip of filter thumbnails below.
class FilterCompareScreen extends ConsumerStatefulWidget {
  const FilterCompareScreen({
    super.key,
    required this.imageBytes,
    this.initialFilter,
    this.preloadedShader,
    this.preloadedUiImage,
    this.initialIntensity,
    this.initialGrainAmount,
    this.initialExposure,
    this.initialSoftFocus,
  });

  final Uint8List imageBytes;
  final FilterModel? initialFilter;

  /// Pre-loaded resources to skip the loading spinner on entry.
  /// When provided, _loadResources() reuses them instead of loading from scratch.
  final LutShaderManager? preloadedShader;
  final ui.Image? preloadedUiImage;

  /// Initial editing values restored from edit history.
  final double? initialIntensity;
  final double? initialGrainAmount;
  final double? initialExposure;
  final double? initialSoftFocus;

  @override
  ConsumerState<FilterCompareScreen> createState() =>
      _FilterCompareScreenState();
}

class _FilterCompareScreenState extends ConsumerState<FilterCompareScreen> {
  ui.Image? _uiImage;
  FilterModel? _selectedFilter;
  double _intensity = 0.8;
  double _softFocus = 0.0;
  double _grainAmount = 0.0;
  double _exposure = 0.0;
  double _temperature = 0.0;
  int _selectedControlTab = 0; // 0=필터, 1=밝기, 2=화사함, 3=그레인, 4=따뜻함
  bool _showOriginal = false;
  bool _isLoading = true;
  bool _isExporting = false;
  double _exportProgress = 0.0;
  LutShaderManager? _shaderManager;
  late LutCache _lutCache;

  /// Known thumbnail groups → asset paths.
  /// Korean filter name prefix → ASCII thumbnail filename.
  static const _thumbnailMap = {
    '봄': 'forest',
    '여름': 'sea',
    '가을': 'sunset',
    '야외 석양': 'sunset',
    '야외 도시-낮': 'city_day',
    '야외 도시-밤': 'city_night',
    '밝은 홀': 'bright_hall',
    '어두운 홀': 'dark_hall',
  };

  /// 슬라이더 이전 정수 값 (각 값마다 햅틱용)
  int _prevIntValue = 0;

  @override
  void initState() {
    super.initState();
    _selectedFilter = widget.initialFilter;
    _intensity = widget.initialIntensity ?? 0.8;
    _grainAmount = widget.initialGrainAmount ?? 0.0;
    _exposure = widget.initialExposure ?? 0.0;
    _softFocus = widget.initialSoftFocus ?? 0.0;
    _lutCache = ref.read(lutCacheProvider);
    _loadResources();
  }

  Future<void> _loadResources() async {
    // Reuse pre-loaded resources when available (skips redundant work)
    if (widget.preloadedShader != null) {
      _shaderManager = widget.preloadedShader;
    } else {
      _shaderManager = LutShaderManager();
      await _shaderManager!.load();
    }

    _uiImage = widget.preloadedUiImage ??
        await ImageUtils.loadImageFromBytes(widget.imageBytes);

    // Pre-load LUT for initially selected filter
    if (_selectedFilter != null) {
      await _lutCache.load(_selectedFilter!.lutAssetPath);
    }

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _loadLutForFilter(FilterModel filter) async {
    if (!_lutCache.has(filter.lutAssetPath)) {
      await _lutCache.load(filter.lutAssetPath);
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    _shaderManager?.dispose();
    _uiImage?.dispose();
    _uiImage = null;
    // Clear LUT cache to free GPU textures when leaving screen
    _lutCache.clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filtersAsync = ref.watch(filtersProvider);

    return Stack(
      children: [
        Scaffold(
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
            title: null,
            actions: [
              if (_isDevMode)
                TextButton(
                  onPressed: _navigateToEditor,
                  child: Text(
                    '다음',
                    style: TextStyle(
                      color: AppTheme.accent1,
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: GestureDetector(
                  onTap: _isExporting ? null : _saveImage,
                  child: Container(
                    width: 72,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: _isExporting ? Colors.transparent : AppTheme.accent1,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: _isExporting
                            ? AppTheme.accent1.withValues(alpha: 0.2)
                            : Colors.transparent,
                        width: 1.5,
                      ),
                    ),
                    child: Text(
                      _isExporting
                          ? '${(_exportProgress * 100).round().toString().padLeft(2, '0')}%'
                          : '저장하기',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _isExporting ? AppTheme.accent1 : Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: Column(
              children: [
                // Large preview (maximized)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: GestureDetector(
                        onLongPressStart: _selectedFilter != null
                            ? (_) {
                                HapticFeedback.lightImpact();
                                setState(() => _showOriginal = true);
                              }
                            : null,
                        onLongPressEnd: _selectedFilter != null
                            ? (_) => setState(() => _showOriginal = false)
                            : null,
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
                                top: 12,
                                left: 0,
                                right: 0,
                                child: Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withValues(alpha: 0.5),
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: const Text(
                                      '원본',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                      ),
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

                // Control tab bar (iPhone-style) - 아이콘 탭 바
                _buildControlBar(),

                // Active slider (shown when non-filter tab selected)
                _buildActiveSlider(),

                const SizedBox(height: 10),

                // Filter thumbnails strip (always visible) - 제일 하단
                filtersAsync.when(
                  data: (filters) => _buildFilterStrip(filters),
                  loading: () => const _FilterStripSkeleton(),
                  error: (e, _) => SizedBox(
                    height: 88,
                    child: Center(
                      child: Text('\ud544\ud130 \ub85c\ub4dc \uc2e4\ud328', style: TextStyle(color: AppTheme.textSecondary)),
                    ),
                  ),
                ),

                SizedBox(height: MediaQuery.of(context).padding.bottom + 4),
              ],
            ),
        ),
        // Full screen loading overlay (covers AppBar too)
        if (_isLoading)
          Container(
            color: AppTheme.accent1.withValues(alpha: 0.3),
            child: const Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),
          ),
      ],
    );
  }

  Widget _buildPreview() {
    if (_uiImage == null) {
      return Container(color: AppTheme.surface);
    }

    if (_shaderManager != null && _shaderManager!.isLoaded) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final imageAspect = _uiImage!.width / _uiImage!.height;
          final containerAspect = constraints.maxWidth / constraints.maxHeight;

          double renderWidth, renderHeight;
          if (imageAspect > containerAspect) {
            renderWidth = constraints.maxWidth;
            renderHeight = constraints.maxWidth / imageAspect;
          } else {
            renderHeight = constraints.maxHeight;
            renderWidth = constraints.maxHeight * imageAspect;
          }

          final size = Size(renderWidth, renderHeight);

          // Get LUT texture for selected filter
          LutCacheEntry? lutEntry;
          if (_selectedFilter != null) {
            lutEntry = _lutCache.get(_selectedFilter!.lutAssetPath);
          }

          // When showing original (long-press), pass identity params
          // so the image stays in the exact same position/size.
          final showOrig = _showOriginal;

          _shaderManager!.configure(
            size: size,
            strength: showOrig ? 0.0 : (_selectedFilter != null ? _intensity : 0.0),
            inputImage: _uiImage!,
            lutTexture: lutEntry?.texture,
            lutSize: lutEntry?.size ?? 0,
            grainAmount: showOrig ? 0.0 : _grainAmount,
            grainSize: _selectedFilter?.grainSize ?? 25.0,
            grainFrequency: _selectedFilter?.grainFrequency ?? 50.0,
            originalWidth: _uiImage!.width.toDouble(),
            adjustments: showOrig ? const AdjustmentParams() : AdjustmentParams(
              exposure: _exposure,
              softFocus: _softFocus,
              filmBlur: _selectedFilter?.filmBlur ?? 0.0,
              temperature: _temperature,
            ),
          );

          return Center(
            child: SizedBox(
              width: renderWidth,
              height: renderHeight,
              child: CustomPaint(
                painter: ShaderPainter(shader: _shaderManager!.shader!),
                size: size,
              ),
            ),
          );
        },
      );
    }

    return Center(
      child: Image.memory(widget.imageBytes, fit: BoxFit.contain),
    );
  }

  /// Slider for the currently selected control tab.
  /// Figma 디자인: 왼쪽에 값, 오른쪽에 슬라이더만 표시.
  Widget _buildActiveSlider() {
    // 현재 선택된 탭의 값과 범위 가져오기
    double value;
    double min;
    double max;
    void Function(double) onChanged;

    // 아이폰 사진 편집 스타일 햅틱 + 0 스냅
    double applyHapticAndSnap(double v, {bool hasZero = true}) {
      final intValue = v.round();

      // 각 정수 값 변경시 약한 햅틱
      if (intValue != _prevIntValue) {
        if (intValue == 0 && hasZero) {
          // 0일 때 조금 더 강한 햅틱
          HapticFeedback.lightImpact();
        } else {
          // 일반 값은 아주 약한 햅틱
          HapticFeedback.selectionClick();
        }
        _prevIntValue = intValue;
      }

      // 0 근처에서 아주 약한 스냅 (±0.5 범위)
      if (hasZero && v.abs() < 0.5) {
        return 0;
      }
      return v;
    }

    switch (_selectedControlTab) {
      case 0: // 필터 (Filter Intensity)
        value = _intensity * 100;
        min = 0;
        max = 100;
        onChanged = (v) {
          applyHapticAndSnap(v, hasZero: false);
          setState(() => _intensity = v / 100);
        };
      case 1: // 밝기 (Exposure)
        value = _exposure * 100;
        min = -100;
        max = 100;
        onChanged = (v) {
          final result = applyHapticAndSnap(v, hasZero: true);
          setState(() => _exposure = result / 100);
        };
      case 2: // 화사함 (Soft Focus)
        value = _softFocus * 200;
        min = 0;
        max = 100;
        onChanged = (v) {
          applyHapticAndSnap(v, hasZero: false);
          setState(() => _softFocus = v / 200);
        };
      case 3: // 그레인 (Grain)
        value = _grainAmount;
        min = 0;
        max = 100;
        onChanged = (v) {
          applyHapticAndSnap(v, hasZero: false);
          setState(() => _grainAmount = v);
        };
      case 4: // 따뜻함 (Temperature)
        value = _temperature * 200;
        min = -100;
        max = 100;
        onChanged = (v) {
          final result = applyHapticAndSnap(v, hasZero: true);
          setState(() => _temperature = result / 200);
        };
      default:
        return const SizedBox.shrink();
    }

    final displayValue = value.round();
    // 원본 선택 + 필터 탭일 때 비활성화
    final isSliderEnabled = !(_selectedControlTab == 0 && _selectedFilter == null);

    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 값 (가운데, 슬라이더 위)
          Text(
            displayValue.toString(),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: !isSliderEnabled
                  ? AppTheme.textSecondary.withValues(alpha: 0.3)
                  : AppTheme.textPrimary,
            ),
          ),
          // 애플 스타일 틱 슬라이더 (스크롤 방식)
          _AppleScrollingTickSlider(
            value: value,
            min: min,
            max: max,
            onChanged: onChanged,
            activeColor: AppTheme.accent1,
            inactiveColor: const Color(0xFF000000).withValues(alpha: 0.15),
            enabled: isSliderEnabled,
          ),
        ],
      ),
    );
  }

  /// iPhone-style horizontal control tab bar with SVG icons.
  Widget _buildControlBar() {
    const tabs = [
      (svg: 'assets/img/ic_img_filter_filter.svg', label: '필터'),
      (svg: 'assets/img/ic_img_filter_brightness.svg', label: '밝기'),
      (svg: 'assets/img/ic_img_filter_shine.svg', label: '화사함'),
      (svg: 'assets/img/ic_img_filter_grain.svg', label: '그레인'),
      (svg: 'assets/img/ic_img_filter_wb.svg', label: '따뜻함'),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: List.generate(tabs.length, (i) {
          final isSelected = _selectedControlTab == i;

          return GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              setState(() => _selectedControlTab = i);
            },
            behavior: HitTestBehavior.opaque,
            child: Opacity(
              opacity: isSelected ? 1.0 : 0.3,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SvgPicture.asset(
                    tabs[i].svg,
                    width: 28,
                    height: 28,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tabs[i].label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w800,
                      color: isSelected ? AppTheme.accent1 : AppTheme.accent1,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildFilterStrip(List<FilterModel> filters) {
    return SizedBox(
      height: 88,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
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
                  _intensity = 0.8;
                  _softFocus = 0.0;
                  _grainAmount = 0.0;
                  _exposure = 0.0;
                  _temperature = 0.0;
                });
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
                _softFocus = filter.softFocus;
                _grainAmount = filter.grainAmount;
                _exposure = 0.0;
                _temperature = 0.0;
              });
              _loadLutForFilter(filter);
            },
          );
        },
      ),
    );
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

  /// GPU-accelerated export: renders the shader at original resolution
  /// using Picture.toImage(), then encodes to JPEG. Much faster than
  /// the CPU isolate path because the GPU processes all pixels in parallel.
  Future<Uint8List> _gpuExport() async {
    final width = _uiImage!.width.toDouble();
    final height = _uiImage!.height.toDouble();
    final size = Size(width, height);

    // Load LUT
    LutCacheEntry? lutEntry;
    if (_selectedFilter != null) {
      lutEntry = await _lutCache.load(_selectedFilter!.lutAssetPath);
    }

    final adjustments = AdjustmentParams(
      exposure: _exposure,
      softFocus: _softFocus,
      filmBlur: _selectedFilter?.filmBlur ?? 0.0,
      temperature: _temperature,
    );

    // Configure shader at original image resolution
    _shaderManager!.configure(
      size: size,
      strength: _selectedFilter != null ? _intensity : 0.0,
      inputImage: _uiImage!,
      lutTexture: lutEntry?.texture,
      lutSize: lutEntry?.size ?? 0,
      grainAmount: _grainAmount,
      grainSize: _selectedFilter?.grainSize ?? 25.0,
      grainFrequency: _selectedFilter?.grainFrequency ?? 50.0,
      originalWidth: width,
      adjustments: adjustments,
    );

    // Render shader to offscreen image via Picture
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()..shader = _shaderManager!.shader!;
    canvas.drawRect(Rect.fromLTWH(0, 0, width, height), paint);
    final picture = recorder.endRecording();
    final image = await picture.toImage(width.toInt(), height.toInt());
    picture.dispose();

    // Encode to JPEG bytes
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();

    if (byteData == null) throw Exception('GPU 렌더링 실패');

    // Convert PNG to JPEG in isolate for smaller file size
    final pngBytes = byteData.buffer.asUint8List();
    return await Isolate.run(() {
      final decoded = img.decodePng(pngBytes);
      if (decoded == null) return pngBytes;
      return Uint8List.fromList(img.encodeJpg(decoded, quality: 95));
    });
  }

  Future<void> _saveImage() async {
    if (_isExporting) return;
    setState(() {
      _isExporting = true;
      _exportProgress = 0.0;
    });

    try {
      if (!mounted) return;

      // GPU-accelerated export
      setState(() => _exportProgress = 0.1);
      final processedBytes = await _gpuExport();
      setState(() => _exportProgress = 0.8);

      // Save to gallery
      final hasAccess = await Gal.hasAccess(toAlbum: true);
      if (!hasAccess) {
        final granted = await Gal.requestAccess(toAlbum: true);
        if (!granted) {
          throw Exception('사진 앨범 접근 권한이 필요합니다.');
        }
      }
      final fileName = 'WeddingSnap_${DateTime.now().millisecondsSinceEpoch}';
      await Gal.putImageBytes(processedBytes, name: fileName);
      setState(() => _exportProgress = 1.0);

      // Save to edit history
      try {
        final repo = ref.read(editHistoryRepositoryProvider);
        final adjustments = AdjustmentParams(
          exposure: _exposure,
          softFocus: _softFocus,
          filmBlur: _selectedFilter?.filmBlur ?? 0.0,
          temperature: _temperature,
        );
        final entry = EditHistoryEntry(
          id: DateTime.now().millisecondsSinceEpoch.toString(),
          createdAt: DateTime.now(),
          originalImagePath: '',
          thumbnailPath: '',
          filterLutAssetPath: _selectedFilter?.lutAssetPath,
          filterIntensity: _intensity,
          grainAmount: _grainAmount,
          grainSize: _selectedFilter?.grainSize ?? 25.0,
          grainRoughness: _selectedFilter?.grainFrequency ?? 50.0,
          adjustments: adjustments,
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
            content: Text('사진이 앨범에 저장되었어요! 🌸'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        Navigator.of(context).popUntil((route) => route.isFirst);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('저장 실패: $e'),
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

  void _navigateToEditor() {
    Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => EditorScreen(
          imageBytes: widget.imageBytes,
          uiImage: _uiImage!,
          selectedFilter: _selectedFilter,
          filterIntensity: _intensity,
          initialAdjustments: (_softFocus > 0.001 || _exposure != 0.0 || _temperature != 0.0)
              ? AdjustmentParams(softFocus: _softFocus, exposure: _exposure, temperature: _temperature)
              : null,
          initialGrainAmount: _grainAmount,
        ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0.05, 0),
                end: Offset.zero,
              ).animate(CurvedAnimation(
                parent: animation,
                curve: Curves.easeOutCubic,
              )),
              child: child,
            ),
          );
        },
        transitionDuration: const Duration(milliseconds: 300),
      ),
    );
  }
}

/// 애플 사진 편집 스타일 스크롤 틱 슬라이더
/// 눈금자가 좌우로 움직이고, 가운데 지시선은 고정
class _AppleScrollingTickSlider extends StatelessWidget {
  const _AppleScrollingTickSlider({
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
    required this.activeColor,
    required this.inactiveColor,
    this.enabled = true,
  });

  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;
  final Color activeColor;
  final Color inactiveColor;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewportWidth = constraints.maxWidth;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: enabled
              ? (details) {
                  // 드래그 방향과 반대로 값 변경 (눈금자를 당기는 느낌)
                  final delta = -details.delta.dx;
                  final range = max - min;
                  // 픽셀당 값 변화량 (전체 범위를 화면 너비 * 2 정도로)
                  final sensitivity = range / (viewportWidth * 1.5);
                  final newValue = (value + delta * sensitivity).clamp(min, max);
                  onChanged(newValue);
                }
              : null,
          child: ClipRect(
            child: SizedBox(
              height: 44,
              width: viewportWidth,
              child: CustomPaint(
                size: Size(viewportWidth, 44),
                painter: _AppleScrollingTickPainter(
                  value: value,
                  min: min,
                  max: max,
                  viewportWidth: viewportWidth,
                  activeColor: activeColor,
                  inactiveColor: inactiveColor,
                  enabled: enabled,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AppleScrollingTickPainter extends CustomPainter {
  _AppleScrollingTickPainter({
    required this.value,
    required this.min,
    required this.max,
    required this.viewportWidth,
    required this.activeColor,
    required this.inactiveColor,
    this.enabled = true,
  });

  final double value;
  final double min;
  final double max;
  final double viewportWidth;
  final Color activeColor;
  final Color inactiveColor;
  final bool enabled;

  @override
  void paint(Canvas canvas, Size size) {
    final centerX = size.width / 2;
    final centerY = size.height / 2;

    // 틱 간격: 4단위마다, 10px 간격
    const tickInterval = 4;
    const pixelsPerTick = 10.0;
    const pixelsPerUnit = pixelsPerTick / tickInterval; // 2.5
    final range = max - min;
    final totalWidth = range * pixelsPerUnit;

    // 현재 값 기준으로 오프셋 계산 (현재 값이 중앙에 오도록)
    final valueRatio = (value - min) / range;
    final offset = centerX - (valueRatio * totalWidth);

    // 화면에 보이는 범위만 그리기
    final startValue = ((0 - offset) / pixelsPerUnit + min).floor();
    final endValue = ((size.width - offset) / pixelsPerUnit + min).ceil();

    // 틱 색상 (enabled 상태에 따라 투명도 조절)
    final disabledAlphaMultiplier = enabled ? 1.0 : 0.3;
    final tick10Color = const Color(0xFF000000)
        .withValues(alpha: 0.2 * disabledAlphaMultiplier); // 10단위: black 20%
    final tickNormalColor = const Color(0xFF000000)
        .withValues(alpha: 0.1 * disabledAlphaMultiplier); // 일반: black 10%

    // 모든 틱 동일 높이, 동일 두께
    const tickHeight = 12.0;
    const strokeWidth = 1.0;

    for (int i = startValue; i <= endValue; i++) {
      if (i < min || i > max) continue;
      if (i % tickInterval != 0) continue; // 4단위마다만 그리기

      final x = ((i - min) / range) * totalWidth + offset;

      // 색상: 10단위는 black 40%, 나머지는 black 20%
      final tickColor = (i % 10 == 0) ? tick10Color : tickNormalColor;

      final paint = Paint()
        ..color = tickColor
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.round;

      canvas.drawLine(
        Offset(x, centerY - tickHeight / 2),
        Offset(x, centerY + tickHeight / 2),
        paint,
      );
    }

    // 가운데 고정 지시선 (비활성화 시 흐리게)
    final indicatorPaint = Paint()
      ..color = enabled ? activeColor : activeColor.withValues(alpha: 0.3)
      ..strokeWidth = 1.0
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      Offset(centerX, centerY - 14),
      Offset(centerX, centerY + 14),
      indicatorPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _AppleScrollingTickPainter oldDelegate) {
    return value != oldDelegate.value ||
        min != oldDelegate.min ||
        max != oldDelegate.max ||
        viewportWidth != oldDelegate.viewportWidth ||
        activeColor != oldDelegate.activeColor ||
        inactiveColor != oldDelegate.inactiveColor ||
        enabled != oldDelegate.enabled;
  }
}

/// 필터 스트립 로딩 시 스켈레톤 UI
class _FilterStripSkeleton extends StatefulWidget {
  const _FilterStripSkeleton();

  @override
  State<_FilterStripSkeleton> createState() => _FilterStripSkeletonState();
}

class _FilterStripSkeletonState extends State<_FilterStripSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 88,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: 6, // 스켈레톤 개수
        itemBuilder: (context, index) {
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 썸네일 스켈레톤 (FilterThumbnail과 동일한 구조)
                Container(
                  width: 60,
                  height: 60,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: Colors.transparent,
                      width: 2,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: AnimatedBuilder(
                      animation: _controller,
                      builder: (context, _) {
                        return Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment(-1.0 + 2.0 * _controller.value, 0),
                              end: Alignment(1.0 + 2.0 * _controller.value, 0),
                              colors: [
                                AppTheme.accent1.withValues(alpha: 0.15),
                                AppTheme.accent1.withValues(alpha: 0.08),
                                AppTheme.accent1.withValues(alpha: 0.15),
                              ],
                              stops: const [0.0, 0.5, 1.0],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                // 라벨 스켈레톤
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) {
                    return Container(
                      width: 40,
                      height: 12,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        gradient: LinearGradient(
                          begin: Alignment(-1.0 + 2.0 * _controller.value, 0),
                          end: Alignment(1.0 + 2.0 * _controller.value, 0),
                          colors: [
                            AppTheme.accent1.withValues(alpha: 0.15),
                            AppTheme.accent1.withValues(alpha: 0.08),
                            AppTheme.accent1.withValues(alpha: 0.15),
                          ],
                          stops: const [0.0, 0.5, 1.0],
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
