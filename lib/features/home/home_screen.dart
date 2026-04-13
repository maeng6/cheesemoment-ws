import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/theme/app_theme.dart';
import '../../core/utils/color_space_converter.dart';
import '../../core/utils/image_utils.dart';
import '../../data/models/edit_history_entry.dart';
import '../../data/models/filter_model.dart';
import '../../engine/shader/lut_shader_manager.dart';
import '../../providers/filter_providers.dart';
import '../editor/editor_screen.dart';
import '../filter_compare/filter_compare_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final historyAsync = ref.watch(editHistoryProvider);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: SafeArea(
        bottom: false,
        child: historyAsync.when(
          data: (entries) {
            if (entries.isEmpty) {
              return _buildEmptyState(context, theme);
            }
            return _buildContentState(context, ref, theme, entries);
          },
          loading: () => _buildEmptyState(context, theme),
          error: (e, st) => _buildEmptyState(context, theme),
        ),
      ),
    );
  }

  /// 빈 상태: 로고 + 텍스트 + 버튼 화면 중앙 정렬
  Widget _buildEmptyState(BuildContext context, ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // SVG Logo
            SvgPicture.asset(
              'assets/img/img_logo_cheesemoment_basic.svg',
              width: 148,
            ),

            const SizedBox(height: 24),

            // Description text
            Text(
              '인생에서 가장 아름다운 순간을\n웨딩 감성 필터로\n영원히 간직해보세요.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppTheme.textSecondary,
                height: 1.6,
                letterSpacing: 0.2,
              ),
            ),

            const SizedBox(height: 32),

            // Button (inline, not floating)
            Padding(
              padding: const EdgeInsets.only(bottom: 60),
              child: _FloatingSelectButton(
                onTap: () => _pickFromGallery(context),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 사진 있는 상태: 스크롤 콘텐츠 + 하단 고정 버튼
  Widget _buildContentState(
    BuildContext context,
    WidgetRef ref,
    ThemeData theme,
    List<EditHistoryEntry> entries,
  ) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Scrollable content
        SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 30),

              // SVG Logo
              SvgPicture.asset(
                'assets/img/img_logo_cheesemoment_basic.svg',
                width: 148,
              ),

              const SizedBox(height: 16),

              // Description text
              Text(
                '인생에서 가장 아름다운 순간을\n웨딩 감성 필터로\n영원히 간직해보세요.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppTheme.textSecondary,
                  height: 1.6,
                  letterSpacing: 0.2,
                ),
              ),

              const SizedBox(height: 20),

              // History list
              _HistoryList(
                entries: entries,
                onTap: (entry) => _openHistoryEntry(context, ref, entry),
                onDelete: (entry) =>
                    ref.read(editHistoryProvider.notifier).delete(entry.id),
              ),

              // Bottom padding for floating button
              const SizedBox(height: 100),
            ],
          ),
        ),

        // Floating button at bottom
        Positioned(
          left: 16,
          right: 16,
          bottom: 16 + MediaQuery.of(context).padding.bottom,
          child: _FloatingSelectButton(
            onTap: () => _pickFromGallery(context),
          ),
        ),
      ],
    );
  }

  Future<void> _pickFromGallery(BuildContext context) async {
    // Show loading indicator immediately while gallery opens
    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: AppTheme.accent1.withValues(alpha: 0.3),
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
      ),
    );

    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 4096,
      maxHeight: 4096,
    );

    if (picked == null || !context.mounted) {
      if (context.mounted) Navigator.of(context).pop();
      return;
    }

    // Show processing overlay
    if (context.mounted) {
      // Replace simple indicator with processing message
      Navigator.of(context).pop();
    }
    if (!context.mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: AppTheme.accent1.withValues(alpha: 0.3),
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: Colors.white),
              SizedBox(height: 16),
              Text(
                '사진 불러오는 중...',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  decoration: TextDecoration.none,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    try {
      final rawBytes = await picked.readAsBytes();
      final srgbBytes = await ColorSpaceConverter.toSrgb(rawBytes);

      // Combined format check + EXIF fix (single decode) + shader in parallel
      final shader = LutShaderManager();
      final shaderFuture = shader.load();
      final bytes = await ImageUtils.prepareImage(srgbBytes);
      final uiImageFuture = ImageUtils.loadImageFromBytes(bytes);
      await shaderFuture;
      final uiImage = await uiImageFuture;

      if (!context.mounted) return;
      Navigator.of(context).pop(); // dismiss loading dialog

      Navigator.of(context).push(
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) => FilterCompareScreen(
            imageBytes: bytes,
            preloadedShader: shader,
            preloadedUiImage: uiImage,
          ),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.05),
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
    } catch (e, st) {
      debugPrint('_pickFromGallery error: $e');
      debugPrint('$st');
      if (context.mounted) {
        Navigator.of(context).pop(); // dismiss loading dialog
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('사진 로드 실패: $e')),
        );
      }
    }
  }

  Future<void> _openHistoryEntry(
    BuildContext context,
    WidgetRef ref,
    EditHistoryEntry entry,
  ) async {
    // Show loading dialog immediately
    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: AppTheme.accent1.withValues(alpha: 0.3),
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
      ),
    );

    final file = File(entry.originalImagePath);
    Uint8List imageBytes;
    try {
      imageBytes = await file.readAsBytes();
    } catch (e) {
      // File missing or iCloud-offloaded — remove broken entry and bail
      debugPrint('Failed to read original image: $e');
      ref.read(editHistoryProvider.notifier).delete(entry.id);
      if (context.mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('원본 이미지를 찾을 수 없어요'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }

    // Pre-load FilterCompareScreen resources in parallel
    final shader = LutShaderManager();
    final results = await Future.wait([
      shader.load(),
      ImageUtils.loadImageFromBytes(imageBytes),
    ]);
    final uiImage = results[1] as ui.Image;

    if (!context.mounted) return;

    // Resolve FilterModel from lutAssetPath if present
    // Use .future to ensure filters are fully loaded before resolving
    FilterModel? filter;
    if (entry.filterLutAssetPath != null) {
      try {
        final filters = await ref.read(filtersProvider.future);
        filter = filters.where((f) => f.lutAssetPath == entry.filterLutAssetPath).firstOrNull;
      } catch (e) {
        debugPrint('Failed to load filters for history: $e');
      }
    }

    if (!context.mounted) return;

    // Dismiss loading dialog before navigation
    Navigator.of(context).pop();

    // Dev mode (macOS debug): full EditorScreen with all adjustment tabs
    // Production: FilterCompareScreen with filter/intensity/grain/exposure/softFocus only
    final bool isDevMode = kDebugMode && Platform.isMacOS;

    final Widget targetScreen;
    if (isDevMode) {
      targetScreen = EditorScreen(
        imageBytes: imageBytes,
        uiImage: uiImage,
        selectedFilter: filter,
        filterIntensity: entry.filterIntensity,
        initialAdjustments: entry.adjustments,
        initialGrainAmount: entry.grainAmount,
        initialGrainSize: entry.grainSize,
        initialGrainRoughness: entry.grainRoughness,
      );
    } else {
      targetScreen = FilterCompareScreen(
        imageBytes: imageBytes,
        initialFilter: filter,
        preloadedShader: shader,
        preloadedUiImage: uiImage,
        initialIntensity: entry.filterIntensity,
        initialGrainAmount: entry.grainAmount,
        initialExposure: entry.adjustments.exposure,
        initialSoftFocus: entry.adjustments.softFocus,
      );
    }

    Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) => targetScreen,
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: Tween<Offset>(
                begin: const Offset(0, 0.05),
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

// ===========================================================================
// Floating Select Button
// ===========================================================================

class _FloatingSelectButton extends StatefulWidget {
  const _FloatingSelectButton({required this.onTap});

  final VoidCallback onTap;

  @override
  State<_FloatingSelectButton> createState() => _FloatingSelectButtonState();
}

class _FloatingSelectButtonState extends State<_FloatingSelectButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
      reverseDuration: const Duration(milliseconds: 150),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.96).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails _) => _controller.forward();
  void _onTapUp(TapUpDetails _) => _controller.reverse();
  void _onTapCancel() => _controller.reverse();

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _scaleAnimation,
      builder: (context, child) {
        return Transform.scale(
          scale: _scaleAnimation.value,
          child: child,
        );
      },
      child: GestureDetector(
        onTapDown: _onTapDown,
        onTapUp: _onTapUp,
        onTapCancel: _onTapCancel,
        onTap: () {
          HapticFeedback.lightImpact();
          widget.onTap();
        },
        child: Container(
          height: 56,
          decoration: BoxDecoration(
            color: AppTheme.accent1,
            borderRadius: BorderRadius.circular(28),
            boxShadow: [
              BoxShadow(
                color: AppTheme.accent1.withValues(alpha: 0.3),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: const Center(
            child: Text(
              '사진 선택하기',
              style: TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.5,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ===========================================================================
// History List (1-column)
// ===========================================================================

class _HistoryList extends ConsumerStatefulWidget {
  const _HistoryList({
    required this.entries,
    required this.onTap,
    required this.onDelete,
  });

  final List<EditHistoryEntry> entries;
  final ValueChanged<EditHistoryEntry> onTap;
  final ValueChanged<EditHistoryEntry> onDelete;

  @override
  ConsumerState<_HistoryList> createState() => _HistoryListState();
}

class _HistoryListState extends ConsumerState<_HistoryList> {
  bool _isSelectionMode = false;
  final Set<String> _selectedIds = {};

  void _toggleSelectionMode() {
    setState(() {
      _isSelectionMode = !_isSelectionMode;
      _selectedIds.clear();
    });
  }

  void _toggleSelection(String id) {
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
      } else {
        _selectedIds.add(id);
      }
    });
  }

  Future<void> _deleteSelected() async {
    if (_selectedIds.isEmpty) return;

    final count = _selectedIds.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(30),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '삭제',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '$count개의 편집 기록을 삭제할까요?',
                style: const TextStyle(
                  fontSize: 14,
                  color: Color(0xFF949494),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(ctx).pop(true),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.accent1,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                    ),
                    elevation: 0,
                  ),
                  child: const Text(
                    '삭제',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () => Navigator.of(ctx).pop(false),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    '취소',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (confirmed == true && mounted) {
      await ref.read(editHistoryProvider.notifier).deleteMultiple(_selectedIds);
      if (mounted) {
        setState(() {
          _isSelectionMode = false;
          _selectedIds.clear();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Title row with selection button
        SizedBox(
          height: 28,
          child: Row(
            children: [
            const Spacer(),
            if (_isSelectionMode) ...[
              GestureDetector(
                onTap: _selectedIds.isNotEmpty ? _deleteSelected : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                  child: Text(
                    '${_selectedIds.length}개 삭제',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: _selectedIds.isNotEmpty
                          ? AppTheme.accent1
                          : const Color(0xFF949494),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
            ],
            GestureDetector(
              onTap: _toggleSelectionMode,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 10),
                child: Text(
                  _isSelectionMode ? '취소' : '선택',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: _isSelectionMode ? AppTheme.textPrimary : AppTheme.textPrimary,
                  ),
                ),
              ),
            ),
            ],
          ),
        ),
        const SizedBox(height: 10),

        // 1-column list
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: widget.entries.length,
          separatorBuilder: (context, index) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final entry = widget.entries[index];
            return _HistoryCard(
              entry: entry,
              isSelectionMode: _isSelectionMode,
              isSelected: _selectedIds.contains(entry.id),
              onTap: () {
                if (_isSelectionMode) {
                  _toggleSelection(entry.id);
                } else {
                  widget.onTap(entry);
                }
              },
              onDelete: () => widget.onDelete(entry),
            );
          },
        ),

      ],
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.entry,
    required this.onTap,
    required this.onDelete,
    this.isSelectionMode = false,
    this.isSelected = false,
  });

  final EditHistoryEntry entry;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final bool isSelectionMode;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final thumbFile = File(entry.thumbnailPath);

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      onLongPress: isSelectionMode
          ? null
          : () {
              HapticFeedback.mediumImpact();
              _showDeleteDialog(context);
            },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: AspectRatio(
          aspectRatio: 1 / 1,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Thumbnail image
              FutureBuilder<bool>(
                future: thumbFile.exists(),
                builder: (context, snapshot) {
                  if (snapshot.data == true) {
                    return Image.file(
                      thumbFile,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        color: const Color(0xFFFEDFDA),
                        child: const Center(
                          child: Icon(Icons.broken_image_outlined, color: Colors.grey),
                        ),
                      ),
                    );
                  }
                  return Container(
                    color: const Color(0xFFFEDFDA),
                    child: Center(
                      child: SvgPicture.asset(
                        'assets/img/img_logo_cheesemoment_basic.svg',
                        width: 100,
                        colorFilter: ColorFilter.mode(
                          const Color(0xFFF8623F).withValues(alpha: 0.2),
                          BlendMode.srcIn,
                        ),
                      ),
                    ),
                  );
                },
              ),

              // Dim overlay when selected
              if (isSelected)
                Container(
                  color: AppTheme.accent1.withValues(alpha: 0.15),
                ),

              // Border overlay when selected
              if (isSelected)
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: AppTheme.accent1,
                      width: 2.5,
                    ),
                  ),
                ),

              // Top gradient with centered date (only when thumbnail exists)
              FutureBuilder<bool>(
                future: thumbFile.exists(),
                builder: (context, snapshot) {
                  if (snapshot.data != true) {
                    return const SizedBox.shrink();
                  }
                  return Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      height: 60,
                      decoration: BoxDecoration(
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(16),
                          topRight: Radius.circular(16),
                        ),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.2),
                            Colors.black.withValues(alpha: 0),
                          ],
                        ),
                      ),
                      alignment: Alignment.topCenter,
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        _formatDate(entry.createdAt),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  );
                },
              ),

              // Selection check indicator
              if (isSelectionMode)
                Positioned(
                  top: 12,
                  right: 12,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isSelected
                          ? AppTheme.accent1
                          : Colors.black.withValues(alpha: 0.3),
                      border: Border.all(
                        color: isSelected
                            ? AppTheme.accent1
                            : Colors.white.withValues(alpha: 0.8),
                        width: 2,
                      ),
                    ),
                    child: isSelected
                        ? const Icon(Icons.check_rounded,
                            color: Colors.white, size: 18, weight: 700)
                        : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showDeleteDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(30),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '삭제',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.black,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                '이 편집 기록을 삭제할까요?',
                style: TextStyle(
                  fontSize: 14,
                  color: Color(0xFF949494),
                ),
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    onDelete();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.accent1,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(26),
                    ),
                    elevation: 0,
                  ),
                  child: const Text(
                    '삭제',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () => Navigator.of(ctx).pop(),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    '취소',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Colors.black,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _formatDate(DateTime date) {
    return '${date.year}.${date.month}.${date.day}';
  }
}
