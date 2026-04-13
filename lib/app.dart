import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'features/home/home_screen.dart';

/// Filter sample thumbnail asset paths to precache at startup.
const _thumbnailAssets = [
  'assets/thumbnails/forest.jpg',
  'assets/thumbnails/sea.jpg',
  'assets/thumbnails/sunset.jpg',
  'assets/thumbnails/city_day.jpg',
  'assets/thumbnails/city_night.jpg',
  'assets/thumbnails/bright_hall.jpg',
  'assets/thumbnails/dark_hall.jpg',
];

/// Root widget for the Wedding Snap application.
///
/// Sets up the Material app with a wedding-inspired warm theme
/// and routes to the [HomeScreen].
class WeddingSnapApp extends StatefulWidget {
  const WeddingSnapApp({super.key});

  @override
  State<WeddingSnapApp> createState() => _WeddingSnapAppState();
}

class _WeddingSnapAppState extends State<WeddingSnapApp> {
  bool _precached = false;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '치즈모먼트 웨딩스냅',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.themeData,
      home: Builder(
        builder: (context) {
          if (!_precached) {
            _precached = true;
            _precacheThumbnails(context);
          }
          return const HomeScreen();
        },
      ),
    );
  }

  void _precacheThumbnails(BuildContext context) {
    for (final path in _thumbnailAssets) {
      precacheImage(
        AssetImage(path),
        context,
        size: const Size(120, 120),
      );
    }
  }
}
