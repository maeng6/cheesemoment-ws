#!/bin/bash
# =============================================================
# CheeseMoment Filter 추가 에이전트
# =============================================================
# 사용법: ./tool/add_filter.sh <HALD_PNG_폴더경로>
#
# 폴더에 있는 *.png (HALD 적용된 결과물)를 찾아서:
#   1. ICC 프로파일 제거한 clean LUT PNG 생성
#   2. png_to_cube.py로 16-bit .cube 파일 생성 (CPU 내보내기용)
#   3. filter_repository.dart에 FilterModel 자동 등록
# =============================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"
HALD_TOOL="/Users/maeng_6/project/python/hald_generator"
ASSETS_DIR="$PROJECT_DIR/assets/luts"
REPO_FILE="$PROJECT_DIR/lib/data/repositories/filter_repository.dart"

# 아이콘 풀 (순환 사용)
ICONS=("🌸" "☀️" "🌞" "🌻" "🌼" "🍑" "🌅" "🎨" "✨" "🌿" "💐" "🌈")

# ─── 인자 확인 ───
if [ -z "$1" ]; then
    echo "사용법: $0 <HALD_PNG_폴더경로>"
    echo ""
    echo "폴더에 있는 *.png 파일들을 필터로 변환하여 앱에 추가합니다."
    echo "파일명이 필터 ID가 됩니다. (예: blossom.png → id: blossom)"
    exit 1
fi

INPUT_DIR="$1"
if [ ! -d "$INPUT_DIR" ]; then
    echo "❌ 폴더를 찾을 수 없습니다: $INPUT_DIR"
    exit 1
fi

# ─── PNG 파일 검색 (모든 .png) ───
PNG_FILES=()
while IFS= read -r -d '' f; do
    PNG_FILES+=("$f")
done < <(find "$INPUT_DIR" -maxdepth 1 -name "*.png" -print0 | sort -z)

if [ ${#PNG_FILES[@]} -eq 0 ]; then
    echo "❌ .png 파일을 찾을 수 없습니다: $INPUT_DIR"
    exit 1
fi

echo "🎨 CheeseMoment Filter 추가 에이전트"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "입력 폴더: $INPUT_DIR"
echo "발견된 파일: ${#PNG_FILES[@]}개"
echo ""

# ─── Python venv 활성화 ───
if [ -d "$HALD_TOOL/venv" ]; then
    source "$HALD_TOOL/venv/bin/activate"
fi

# ─── 기존 필터 ID 목록 가져오기 ───
existing_ids() {
    grep "id: '" "$REPO_FILE" | sed "s/.*id: '\\(.*\\)'.*/\\1/"
}

ADDED=0
SKIPPED=0
ICON_IDX=0

for png_file in "${PNG_FILES[@]}"; do
    filename=$(basename "$png_file")
    # xxx.png → xxx (또는 xxx_lut.png → xxx)
    filter_id="${filename%.png}"
    filter_id="${filter_id%_lut}"
    lut_name="${filter_id}_lut.png"
    cube_name="${filter_id}_filter.cube"

    # 표시 이름: snake_case → Title Case
    display_name=$(echo "$filter_id" | sed 's/_/ /g' | awk '{for(i=1;i<=NF;i++) $i=toupper(substr($i,1,1)) tolower(substr($i,2))}1')

    echo "── $display_name ($filter_id) ──"

    # 이미 등록된 필터인지 확인
    if existing_ids | grep -q "^${filter_id}$"; then
        echo "   ⏭  이미 등록됨, 건너뜀"
        SKIPPED=$((SKIPPED + 1))
        echo ""
        continue
    fi

    # 1. HALD PNG → clean LUT PNG (ICC 프로파일 제거)
    lut_path="$ASSETS_DIR/$lut_name"
    echo "   🖼  Clean LUT PNG 생성 (ICC 제거)..."
    python -c "
import png
r = png.Reader(filename='$png_file')
w, h, rows, info = r.read()
data = list(rows)
writer = png.Writer(width=w, height=h, bitdepth=info['bitdepth'], greyscale=False, alpha=False)
with open('$lut_path', 'wb') as f:
    writer.write(f, data)
print('   ✅ Clean PNG saved (' + str(info['bitdepth']) + '-bit)')
"

    # 2. HALD PNG → .cube (CPU 내보내기용, 16-bit 정밀도)
    cube_path="$ASSETS_DIR/$cube_name"
    echo "   📦 .cube 생성 중..."
    python "$HALD_TOOL/png_to_cube.py" "$png_file" "$cube_path"

    # 3. filter_repository.dart에 등록
    icon="${ICONS[$((ICON_IDX % ${#ICONS[@]}))]}"
    ICON_IDX=$((ICON_IDX + 1))

    # 카테고리 추정 (이름 기반)
    category="FilterCategory.warm"
    if echo "$filter_id" | grep -qi "cool\|cold\|blue\|ice\|shade\|night"; then
        category="FilterCategory.cool"
    elif echo "$filter_id" | grep -qi "bw\|mono\|gray"; then
        category="FilterCategory.bw"
    elif echo "$filter_id" | grep -qi "film\|vintage\|retro"; then
        category="FilterCategory.film"
    fi

    # ];  앞에 새 필터 삽입
    new_entry="      FilterModel(
        id: '$filter_id',
        name: '$display_name',
        lutAssetPath: 'assets/luts/$lut_name',
        category: $category,
        icon: '$icon',
      ),"

    # 마지막 ]; 앞에 삽입
    sed -i '' "/^    ];$/i\\
$new_entry
" "$REPO_FILE"

    echo "   ✅ 등록 완료: $display_name"
    ADDED=$((ADDED + 1))
    echo ""
done

# venv 비활성화
if [ -n "$VIRTUAL_ENV" ]; then
    deactivate 2>/dev/null || true
fi

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "✅ 완료! 추가: ${ADDED}개, 건너뜀: ${SKIPPED}개"

if [ $ADDED -gt 0 ]; then
    echo ""
    echo "📋 다음 단계:"
    echo "   flutter run 으로 앱 실행하여 새 필터 확인"
fi
