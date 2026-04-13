import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

/// A [CustomPainter] that fills a rectangle with a [FragmentShader].
///
/// This is the simplest way to render a shader's output onto a Flutter
/// widget tree via [CustomPaint]. The shader is expected to be fully
/// configured (uniforms and samplers set) before painting.
///
/// Usage:
/// ```dart
/// CustomPaint(
///   painter: ShaderPainter(shader: configuredShader),
///   size: Size(width, height),
/// )
/// ```
class ShaderPainter extends CustomPainter {
  /// The configured fragment shader to paint with.
  final ui.FragmentShader shader;

  /// Creates a [ShaderPainter] with the given [shader].
  const ShaderPainter({required this.shader});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..shader = shader;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height),
      paint,
    );
  }

  /// Always returns true so the widget repaints whenever the shader
  /// configuration changes. The cost of an unnecessary repaint is low
  /// compared to the cost of skipping a needed one.
  @override
  bool shouldRepaint(covariant ShaderPainter oldDelegate) => true;
}
