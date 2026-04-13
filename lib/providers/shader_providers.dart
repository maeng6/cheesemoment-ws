import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cheesemoment_wedding/engine/shader/lut_shader_manager.dart';

/// Provides a shared [LutShaderManager] instance.
///
/// The shader must be loaded once before use. Call
/// `ref.read(shaderManagerProvider).load()` during app initialization.
final shaderManagerProvider = Provider<LutShaderManager>((ref) {
  return LutShaderManager();
});

/// Tracks whether the shader has been loaded.
final shaderLoadedProvider = FutureProvider<bool>((ref) async {
  final manager = ref.read(shaderManagerProvider);
  await manager.load();
  return true;
});
