import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cheesemoment_wedding/app.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Suppress noisy Flutter keyboard assertion errors (macOS Korean input bug)
  FlutterError.onError = (details) {
    if (details.toString().contains('KeyDownEvent') ||
        details.toString().contains('KeyUpEvent') ||
        details.toString().contains('_pressedKeys')) {
      return; // ignore keyboard event bugs
    }
    FlutterError.presentError(details);
  };

  // Set preferred orientations
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);

  // Set system UI overlay style for wedding theme
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Color(0xFFFFFAF5),
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  runApp(
    const ProviderScope(
      child: WeddingSnapApp(),
    ),
  );
}
