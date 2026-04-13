import 'package:camera/camera.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Provides the list of available cameras on the device.
final availableCamerasProvider = FutureProvider<List<CameraDescription>>((ref) async {
  return await availableCameras();
});

/// Tracks which camera is currently selected (0 = back, 1 = front).
final selectedCameraIndexProvider = StateProvider<int>((ref) => 0);

/// Flash mode state.
final flashModeProvider = StateProvider<FlashMode>((ref) => FlashMode.off);
