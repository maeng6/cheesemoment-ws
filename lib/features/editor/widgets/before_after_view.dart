import 'dart:typed_data';
import 'package:flutter/material.dart';

/// A widget that shows before/after comparison.
///
/// Long press to show the original image, release to show the edited version.
class BeforeAfterView extends StatefulWidget {
  const BeforeAfterView({
    super.key,
    required this.originalImageBytes,
    required this.editedChild,
  });

  /// Original image bytes (before edits).
  final Uint8List originalImageBytes;

  /// The edited preview widget.
  final Widget editedChild;

  @override
  State<BeforeAfterView> createState() => _BeforeAfterViewState();
}

class _BeforeAfterViewState extends State<BeforeAfterView> {
  bool _showOriginal = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onLongPressStart: (_) => setState(() => _showOriginal = true),
      onLongPressEnd: (_) => setState(() => _showOriginal = false),
      child: Stack(
        fit: StackFit.expand,
        children: [
          AnimatedCrossFade(
            firstChild: widget.editedChild,
            secondChild: Image.memory(
              widget.originalImageBytes,
              fit: BoxFit.contain,
            ),
            crossFadeState: _showOriginal
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 150),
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
                    '\uc6d0\ubcf8',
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
    );
  }
}
