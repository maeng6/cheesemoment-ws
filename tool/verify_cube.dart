// ignore_for_file: avoid_print

// HALD PNG에서 직접 읽은 색상값과 .cube 파일의 값을 비교하여
// .cube 변환의 정확도를 검증합니다.
//
// Usage: dart run tool/verify_cube.dart <hald.png> <filter.cube>

import 'dart:io';
import 'dart:math';
import 'package:image/image.dart' as img;

void main(List<String> args) {
  if (args.length < 2) {
    print('Usage: dart run tool/verify_cube.dart <hald.png> <filter.cube>');
    exit(1);
  }

  final haldPath = args[0];
  final cubePath = args[1];

  // 1. HALD PNG 읽기
  final haldBytes = File(haldPath).readAsBytesSync();
  final haldImage = img.decodePng(haldBytes);
  if (haldImage == null) {
    print('HALD PNG 디코딩 실패');
    exit(1);
  }
  print('HALD PNG: ${haldImage.width}x${haldImage.height}');

  // 2. .cube 파일 읽기
  final cubeContent = File(cubePath).readAsStringSync();
  final cubeEntries = <List<double>>[];
  int? lutSize;

  for (final line in cubeContent.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) continue;
    if (trimmed.startsWith('LUT_3D_SIZE')) {
      lutSize = int.tryParse(trimmed.split(RegExp(r'\s+')).last);
      continue;
    }
    if (trimmed.startsWith('#') || trimmed.startsWith('TITLE') || trimmed.startsWith('DOMAIN')) continue;

    final parts = trimmed.split(RegExp(r'\s+'));
    if (parts.length >= 3) {
      final r = double.tryParse(parts[0]);
      final g = double.tryParse(parts[1]);
      final b = double.tryParse(parts[2]);
      if (r != null && g != null && b != null) {
        cubeEntries.add([r, g, b]);
      }
    }
  }

  if (lutSize == null) {
    print('.cube 파일에서 LUT_3D_SIZE를 찾을 수 없음');
    exit(1);
  }

  print('.cube LUT 크기: $lutSize, 엔트리 수: ${cubeEntries.length}');
  print('');

  // 3. HALD PNG에서 직접 색상을 읽고 .cube와 비교
  const tilesPerRow = 8;
  double maxDiff = 0;
  double totalDiff = 0;
  int sampleCount = 0;
  int bigDiffCount = 0;

  // 주요 색상 포인트 비교
  print('=== 주요 색상 포인트 비교 (HALD PNG vs .cube) ===');
  print('');

  final testPoints = <String, List<int>>{
    '검은색 (0,0,0)': [0, 0, 0],
    '흰색 (63,63,63)': [63, 63, 63],
    '중간 회색 (32,32,32)': [32, 32, 32],
    '빨강 (63,0,0)': [63, 0, 0],
    '녹색 (0,63,0)': [0, 63, 0],
    '파랑 (0,0,63)': [0, 0, 63],
    '따뜻한 스킨 (40,25,20)': [40, 25, 20],
    '하늘 파랑 (20,30,45)': [20, 30, 45],
    '핑크 (45,25,30)': [45, 25, 30],
    '밝은 그레이 (48,48,48)': [48, 48, 48],
    '어두운 그레이 (16,16,16)': [16, 16, 16],
  };

  for (final entry in testPoints.entries) {
    final name = entry.key;
    final red = entry.value[0];
    final green = entry.value[1];
    final blue = entry.value[2];

    // HALD에서 직접 읽기
    final tileRow = blue ~/ tilesPerRow;
    final tileCol = blue % tilesPerRow;
    final px = tileCol * lutSize + red;
    final py = tileRow * lutSize + green;
    final haldPixel = haldImage.getPixel(px, py);
    final haldR = haldPixel.r.toDouble();
    final haldG = haldPixel.g.toDouble();
    final haldB = haldPixel.b.toDouble();

    // .cube에서 읽기
    final cubeIdx = blue * lutSize * lutSize + green * lutSize + red;
    final cubeR = cubeEntries[cubeIdx][0] * 255;
    final cubeG = cubeEntries[cubeIdx][1] * 255;
    final cubeB = cubeEntries[cubeIdx][2] * 255;

    final diffR = (haldR - cubeR).abs();
    final diffG = (haldG - cubeG).abs();
    final diffB = (haldB - cubeB).abs();
    final maxChDiff = max(diffR, max(diffG, diffB));

    print('[$name] (R=$red, G=$green, B=$blue)');
    print('  HALD PNG: (${haldR.round()}, ${haldG.round()}, ${haldB.round()})');
    print('  .cube:    (${cubeR.toStringAsFixed(1)}, ${cubeG.toStringAsFixed(1)}, ${cubeB.toStringAsFixed(1)})');
    print('  차이:     ΔR=${diffR.toStringAsFixed(1)}, ΔG=${diffG.toStringAsFixed(1)}, ΔB=${diffB.toStringAsFixed(1)} (최대: ${maxChDiff.toStringAsFixed(1)})');
    print('');
  }

  // 4. 전체 LUT 엔트리 비교 (정확도 통계)
  print('=== 전체 LUT 정확도 통계 ===');
  for (int b = 0; b < lutSize; b++) {
    for (int g = 0; g < lutSize; g++) {
      for (int r = 0; r < lutSize; r++) {
        final tileRow = b ~/ tilesPerRow;
        final tileCol = b % tilesPerRow;
        final px = tileCol * lutSize + r;
        final py = tileRow * lutSize + g;

        final haldPixel = haldImage.getPixel(px, py);
        final haldR = haldPixel.r.toDouble();
        final haldG = haldPixel.g.toDouble();
        final haldB = haldPixel.b.toDouble();

        final cubeIdx = b * lutSize * lutSize + g * lutSize + r;
        final cubeR = cubeEntries[cubeIdx][0] * 255;
        final cubeG = cubeEntries[cubeIdx][1] * 255;
        final cubeB = cubeEntries[cubeIdx][2] * 255;

        final diffR = (haldR - cubeR).abs();
        final diffG = (haldG - cubeG).abs();
        final diffB = (haldB - cubeB).abs();
        final maxChDiff = max(diffR, max(diffG, diffB));

        maxDiff = max(maxDiff, maxChDiff);
        totalDiff += maxChDiff;
        sampleCount++;
        if (maxChDiff > 2) bigDiffCount++;
      }
    }
  }

  print('총 엔트리: $sampleCount');
  print('최대 채널 차이: ${maxDiff.toStringAsFixed(2)}');
  print('평균 채널 차이: ${(totalDiff / sampleCount).toStringAsFixed(4)}');
  print('2 이상 차이 엔트리: $bigDiffCount (${(bigDiffCount / sampleCount * 100).toStringAsFixed(2)}%)');
  print('');

  if (maxDiff < 1.5) {
    print('✅ .cube 변환 정확도: 우수 (HALD PNG와 거의 동일)');
    print('→ 색감 차이의 원인은 .cube 파일이 아닌 다른 곳에 있음');
  } else if (maxDiff < 5) {
    print('⚠️ .cube 변환 정확도: 양호 (약간의 반올림 차이)');
  } else {
    print('❌ .cube 변환 정확도: 문제 있음 (큰 차이 발견)');
    print('→ .cube 파일을 다시 생성해야 할 수 있음');
  }
}
