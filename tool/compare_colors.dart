// ignore_for_file: avoid_print

// 라이트룸 참조 이미지와 앱 출력 이미지의 색상을 비교하고,
// .cube LUT 매핑의 정확도를 검증하는 도구.
//
// Usage: dart run tool/compare_colors.dart <lightroom.jpg> <app_output.jpg> [cube_file]

import 'dart:io';
import 'dart:math';
import 'package:image/image.dart' as img;

void main(List<String> args) {
  if (args.length < 2) {
    print('Usage: dart run tool/compare_colors.dart <lightroom.jpg> <app_output.jpg> [cube_file]');
    exit(1);
  }

  final lrPath = args[0];
  final appPath = args[1];
  final cubePath = args.length >= 3 ? args[2] : null;

  // 1. 두 이미지 로드
  final lrImage = img.decodeImage(File(lrPath).readAsBytesSync());
  final appImage = img.decodeImage(File(appPath).readAsBytesSync());

  if (lrImage == null || appImage == null) {
    print('이미지 디코딩 실패');
    exit(1);
  }

  print('=== 이미지 정보 ===');
  print('라이트룸: ${lrImage.width}x${lrImage.height}');
  print('앱 출력:  ${appImage.width}x${appImage.height}');
  print('');

  // 2. 해상도 맞추기 (작은 쪽에 맞춤)
  final w = min(lrImage.width, appImage.width);
  final h = min(lrImage.height, appImage.height);

  // 3. 여러 영역에서 색상 샘플링 비교
  print('=== 영역별 평균 색상 비교 (RGB 0-255) ===');
  print('');

  final regions = <String, List<double>>{
    '하늘 (상단 중앙)': [0.5, 0.05],
    '벚꽃 (밝은 핑크)': [0.4, 0.2],
    '나무 줄기 (어두운 갈색)': [0.35, 0.35],
    '건물 (밝은 영역)': [0.6, 0.4],
    '호수 반영 (중간톤)': [0.5, 0.55],
    '나뭇잎 (하단 녹색)': [0.4, 0.85],
    '그림자 (어두운 영역)': [0.5, 0.7],
    '전체 중앙': [0.5, 0.5],
  };

  double totalDiffR = 0, totalDiffG = 0, totalDiffB = 0;
  int sampleCount = 0;

  for (final entry in regions.entries) {
    final name = entry.key;
    final cx = (entry.value[0] * w).round();
    final cy = (entry.value[1] * h).round();
    final sampleSize = 20; // 20x20 영역 평균

    final lrAvg = _sampleRegion(lrImage, cx, cy, sampleSize);
    final appAvg = _sampleRegion(appImage, cx, cy, sampleSize);

    final dr = lrAvg[0] - appAvg[0];
    final dg = lrAvg[1] - appAvg[1];
    final db = lrAvg[2] - appAvg[2];

    totalDiffR += dr;
    totalDiffG += dg;
    totalDiffB += db;
    sampleCount++;

    print('[$name]');
    print('  라이트룸: R=${lrAvg[0].toStringAsFixed(1)} G=${lrAvg[1].toStringAsFixed(1)} B=${lrAvg[2].toStringAsFixed(1)}');
    print('  앱 출력:  R=${appAvg[0].toStringAsFixed(1)} G=${appAvg[1].toStringAsFixed(1)} B=${appAvg[2].toStringAsFixed(1)}');
    print('  차이:     ΔR=${dr.toStringAsFixed(1)} ΔG=${dg.toStringAsFixed(1)} ΔB=${db.toStringAsFixed(1)}');
    print('');
  }

  print('=== 전체 요약 ===');
  print('평균 차이: ΔR=${(totalDiffR / sampleCount).toStringAsFixed(1)} '
      'ΔG=${(totalDiffG / sampleCount).toStringAsFixed(1)} '
      'ΔB=${(totalDiffB / sampleCount).toStringAsFixed(1)}');
  print('');

  // 4. 전체 이미지 통계
  print('=== 전체 이미지 히스토그램 비교 ===');
  _compareHistograms(lrImage, appImage);

  // 5. 그레인 분석
  print('');
  print('=== 그레인 분석 ===');
  _analyzeGrain(lrImage, '라이트룸');
  _analyzeGrain(appImage, '앱 출력');

  // 6. .cube 파일 분석 (옵션)
  if (cubePath != null) {
    print('');
    print('=== .cube LUT 분석 ===');
    _analyzeCube(cubePath);
  }
}

List<double> _sampleRegion(img.Image image, int cx, int cy, int size) {
  double r = 0, g = 0, b = 0;
  int count = 0;
  final halfSize = size ~/ 2;

  for (int dy = -halfSize; dy < halfSize; dy++) {
    for (int dx = -halfSize; dx < halfSize; dx++) {
      final x = (cx + dx).clamp(0, image.width - 1);
      final y = (cy + dy).clamp(0, image.height - 1);
      final pixel = image.getPixel(x, y);
      r += pixel.r;
      g += pixel.g;
      b += pixel.b;
      count++;
    }
  }

  return [r / count, g / count, b / count];
}

void _compareHistograms(img.Image lr, img.Image app) {
  double lrMeanR = 0, lrMeanG = 0, lrMeanB = 0;
  double appMeanR = 0, appMeanG = 0, appMeanB = 0;
  int lrCount = 0, appCount = 0;

  // 전체 이미지 평균 밝기
  final step = 10; // 10픽셀마다 샘플링 (속도)
  for (int y = 0; y < lr.height; y += step) {
    for (int x = 0; x < lr.width; x += step) {
      final p = lr.getPixel(x, y);
      lrMeanR += p.r;
      lrMeanG += p.g;
      lrMeanB += p.b;
      lrCount++;
    }
  }
  for (int y = 0; y < app.height; y += step) {
    for (int x = 0; x < app.width; x += step) {
      final p = app.getPixel(x, y);
      appMeanR += p.r;
      appMeanG += p.g;
      appMeanB += p.b;
      appCount++;
    }
  }

  lrMeanR /= lrCount; lrMeanG /= lrCount; lrMeanB /= lrCount;
  appMeanR /= appCount; appMeanG /= appCount; appMeanB /= appCount;

  final lrLum = 0.2126 * lrMeanR + 0.7152 * lrMeanG + 0.0722 * lrMeanB;
  final appLum = 0.2126 * appMeanR + 0.7152 * appMeanG + 0.0722 * appMeanB;

  print('라이트룸 평균: R=${lrMeanR.toStringAsFixed(1)} G=${lrMeanG.toStringAsFixed(1)} B=${lrMeanB.toStringAsFixed(1)} (밝기: ${lrLum.toStringAsFixed(1)})');
  print('앱 출력 평균:  R=${appMeanR.toStringAsFixed(1)} G=${appMeanG.toStringAsFixed(1)} B=${appMeanB.toStringAsFixed(1)} (밝기: ${appLum.toStringAsFixed(1)})');
  print('차이:         ΔR=${(lrMeanR - appMeanR).toStringAsFixed(1)} ΔG=${(lrMeanG - appMeanG).toStringAsFixed(1)} ΔB=${(lrMeanB - appMeanB).toStringAsFixed(1)} (Δ밝기: ${(lrLum - appLum).toStringAsFixed(1)})');
}

void _analyzeGrain(img.Image image, String name) {
  // 부드러운 영역(하늘)에서 그레인 측정
  // 인접 픽셀 간 밝기 차이의 표준편차로 측정
  final cx = (image.width * 0.5).round();
  final cy = (image.height * 0.05).round();
  final region = 100;

  final diffs = <double>[];
  for (int y = cy; y < cy + region && y < image.height - 1; y++) {
    for (int x = cx; x < cx + region && x < image.width - 1; x++) {
      final p1 = image.getPixel(x, y);
      final p2 = image.getPixel(x + 1, y);
      final lum1 = 0.2126 * p1.r + 0.7152 * p1.g + 0.0722 * p1.b;
      final lum2 = 0.2126 * p2.r + 0.7152 * p2.g + 0.0722 * p2.b;
      diffs.add((lum1 - lum2).abs());
    }
  }

  final mean = diffs.reduce((a, b) => a + b) / diffs.length;
  final variance = diffs.map((d) => (d - mean) * (d - mean)).reduce((a, b) => a + b) / diffs.length;
  final stddev = sqrt(variance);

  // 그레인 "입자 크기" 측정 — 같은 부호의 연속 차이 길이
  final lumValues = <double>[];
  for (int x = cx; x < cx + region && x < image.width; x++) {
    final p = image.getPixel(x, cy + 10);
    lumValues.add(0.2126 * p.r + 0.7152 * p.g + 0.0722 * p.b);
  }

  // 이동 평균에서의 편차를 계산해 "입자 크기" 추정
  int runLengthSum = 0, runCount = 0, currentRun = 0;
  bool lastPositive = false;
  for (int i = 1; i < lumValues.length; i++) {
    final diff = lumValues[i] - lumValues[i - 1];
    final positive = diff >= 0;
    if (i == 1 || positive == lastPositive) {
      currentRun++;
    } else {
      runLengthSum += currentRun;
      runCount++;
      currentRun = 1;
    }
    lastPositive = positive;
  }
  if (runCount > 0) {
    runLengthSum += currentRun;
    runCount++;
  }
  final avgRunLength = runCount > 0 ? runLengthSum / runCount : 0;

  print('[$name] 그레인 특성 (하늘 영역):');
  print('  인접 픽셀 밝기 차이: 평균=${mean.toStringAsFixed(2)}, 표준편차=${stddev.toStringAsFixed(2)}');
  print('  평균 런 길이 (입자 크기 추정): ${avgRunLength.toStringAsFixed(1)} px');
}

void _analyzeCube(String path) {
  final content = File(path).readAsStringSync();
  final lines = content.split('\n');

  int? lutSize;
  final entries = <List<double>>[];

  for (final line in lines) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) continue;
    if (trimmed.startsWith('LUT_3D_SIZE')) {
      lutSize = int.tryParse(trimmed.split(RegExp(r'\s+')).last);
      continue;
    }
    if (trimmed.startsWith('#') || trimmed.startsWith('TITLE') ||
        trimmed.startsWith('DOMAIN')) {
      continue;
    }

    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length >= 3) {
      final r = double.tryParse(parts[0]);
      final g = double.tryParse(parts[1]);
      final b = double.tryParse(parts[2]);
      if (r != null && g != null && b != null) {
        entries.add([r, g, b]);
      }
    }
  }

  print('LUT 크기: ${lutSize}x${lutSize}x$lutSize');
  print('엔트리 수: ${entries.length}');

  // 검은색 (0,0,0) → 어디로 매핑되는지
  final black = entries[0];
  print('검은색(0,0,0) → (${(black[0] * 255).round()}, ${(black[1] * 255).round()}, ${(black[2] * 255).round()})');

  // 흰색 → 어디로 매핑되는지
  if (lutSize != null) {
    final whiteIdx = (lutSize - 1) * lutSize * lutSize + (lutSize - 1) * lutSize + (lutSize - 1);
    if (whiteIdx < entries.length) {
      final white = entries[whiteIdx];
      print('흰색(255,255,255) → (${(white[0] * 255).round()}, ${(white[1] * 255).round()}, ${(white[2] * 255).round()})');
    }
  }

  // 중간 회색 (0.5, 0.5, 0.5)
  if (lutSize != null) {
    final mid = lutSize ~/ 2;
    final midIdx = mid * lutSize * lutSize + mid * lutSize + mid;
    if (midIdx < entries.length) {
      final gray = entries[midIdx];
      print('중간 회색(128,128,128) → (${(gray[0] * 255).round()}, ${(gray[1] * 255).round()}, ${(gray[2] * 255).round()})');
    }
  }

  // 순수 빨강, 녹색, 파랑
  if (lutSize != null) {
    final maxI = lutSize - 1;
    // 순수 빨강 (1,0,0) → idx = 0*s² + 0*s + maxI
    final redIdx = maxI;
    if (redIdx < entries.length) {
      final red = entries[redIdx];
      print('빨강(255,0,0) → (${(red[0] * 255).round()}, ${(red[1] * 255).round()}, ${(red[2] * 255).round()})');
    }

    // 순수 녹색 (0,1,0) → idx = 0*s² + maxI*s + 0
    final greenIdx = maxI * lutSize;
    if (greenIdx < entries.length) {
      final green = entries[greenIdx];
      print('녹색(0,255,0) → (${(green[0] * 255).round()}, ${(green[1] * 255).round()}, ${(green[2] * 255).round()})');
    }

    // 순수 파랑 (0,0,1) → idx = maxI*s² + 0*s + 0
    final blueIdx = maxI * lutSize * lutSize;
    if (blueIdx < entries.length) {
      final blue = entries[blueIdx];
      print('파랑(0,0,255) → (${(blue[0] * 255).round()}, ${(blue[1] * 255).round()}, ${(blue[2] * 255).round()})');
    }
  }
}
