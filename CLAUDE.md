# 치즈모먼트 웨딩스냅 (CheeseMoment Wedding Snap)

웨딩 사진 전용 필터 앱. 치즈모먼트 앱을 기반으로 웨딩 테마로 커스터마이징.

## 프로젝트 개요

- **Flutter** (SDK ^3.10.8) / **Riverpod** 상태관리
- **GPU 렌더링**: GLSL fragment shader (3D LUT trilinear lookup)
- **CPU 내보내기**: Dart isolate + `image` 패키지
- 패키지명: `cheesemoment_wedding`
- Bundle ID: `com.cheesemoment.weddingsnap`

## 필터 카테고리

| 카테고리 | enum | 필터 수 |
|---------|------|--------|
| 야외 숲 | forest | 2 |
| 야외 바다 | sea | 2 |
| 야외 석양 | sunset | 2 |
| 야외 도시-낮 | cityDay | 2 |
| 야외 도시-밤 | cityNight | 3 |
| 밝은 홀 | brightHall | 1 |
| 어두운 홀 | darkHall | 3 |

## 웨딩 테마 색상

- Background: `#FFFAF5` (Warm White)
- Surface: `#FFF5EC` (Soft Ivory)
- Accent1: `#E8A0B4` (Blush Rose)
- Accent2: `#D4AF72` (Champagne Gold)
- Accent3: `#C7B8D4` (Dusty Lavender)
- Text: `#3A2F35` (Charcoal Rose)

## 프로젝트 구조

```
cheesemoment-wedding/
├── lib/
│   ├── main.dart, app.dart
│   ├── core/ (theme, constants, utils)
│   ├── data/ (models, repositories)
│   ├── engine/ (LUT processing, shaders)
│   ├── features/ (home, camera, gallery, editor, filter_compare, export)
│   └── providers/ (Riverpod)
├── shaders/lut_filter.frag
├── assets/luts/ (13개 .cube LUT 파일)
├── assets/thumbnails/ (7개 카테고리 썸네일)
└── tool/ (LUT 생성 도구)
```

## 빌드

```bash
flutter pub get
flutter run
```

## 새 필터 추가

```bash
# Identity HALD → 라이트룸 프리셋 적용 → .cube 변환
dart run tool/generate_hald_png.dart
dart run tool/hald_to_cube.dart processed.png --title="필터이름"
```

.cube 헤더 카테고리: `# CATEGORY forest|sea|sunset|cityDay|cityNight|brightHall|darkHall`

## 배포 설정

- iOS: `com.cheesemoment.weddingsnap`, 최소 iOS 16.4
- Android: `com.cheesemoment.weddingsnap`, minSdk 26, targetSdk 35

## 엔진 상세 (치즈모먼트 동일)

- 3D LUT trilinear lookup (GPU bilinear + B축 linear, CPU 8-corner manual)
- 60개 보정 파라미터 (Lightroom 스타일)
- Film grain (value noise, 삼각 분포, 휘도 의존)
- Soft focus (GPU 13-tap hexagonal, CPU separable box blur)
- GLSL uniform 15 vec4 슬롯 (60 floats)
