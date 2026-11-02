#!/usr/bin/env bash
# gate-check.sh 시험. 입력 표를 넣고 첫 줄 판정(gate|none)과 표에 든 경로를 확인한다.
# 실행: bash .github/scripts/gate-check.test.sh (저장소 루트에서). gate-check 워크플로가 판정 전에 main 것을 돌린다.
set -u
dir=$(cd "$(dirname "$0")" && pwd)
list="$dir/../gate-paths.txt"
fail=0
T=$'\t'

check() { # 이름, 기대 판정, 표에 있어야 할 글자(없으면 빈 값), tag-only, 입력
  local name="$1" want="$2" grep_for="$3" tags="$4" input="$5" out got
  out=$(printf '%s\n' "$input" | bash "$dir/gate-check.sh" "$list" "$tags")
  got=$(printf '%s\n' "$out" | head -1 | sed -n 's/.*gate-check: \([a-z]*\).*/\1/p')
  if [ "$got" != "$want" ]; then echo "실패: $name (판정 $got, 기대 $want)"; fail=1; return; fi
  if [ -n "$grep_for" ] && ! printf '%s\n' "$out" | grep -qF "$grep_for"; then echo "실패: $name (표에 $grep_for 없음)"; fail=1; return; fi
  echo "통과: $name"
}

check "목록 밖 파일만" none "" "" "modified${T}server/src/main/java/com/chaekmeokja/session/A.java${T}"
check "목록 안 파일" gate "docs/dev/risk.md" "" "modified${T}docs/dev/risk.md${T}"
check "관문 밖으로 이름 바꾸기" gate "옛 경로" "" "renamed${T}docs/x.txt${T}server/src/test/java/com/chaekmeokja/ModularityTest.java"
check "머지된 마이그레이션 수정" gate "머지된 마이그레이션" "" "modified${T}server/src/main/resources/db/migration/V1__init.sql${T}"
check "머지된 마이그레이션 삭제" gate "머지된 마이그레이션" "" "removed${T}server/src/main/resources/db/migration/V1__init.sql${T}"
check "새 마이그레이션" none "" "" "added${T}server/src/main/resources/db/migration/V9__new.sql${T}"
check "태그만 뗀 인수 테스트" none "" tag-only "modified${T}server/src/test/java/com/chaekmeokja/acceptance/settings/S.java${T}"
check "태그 말고도 바뀐 인수 테스트" gate "인수 테스트" "" "modified${T}server/src/test/java/com/chaekmeokja/acceptance/settings/S.java${T}"

check "새 인수 테스트 파일" none "" "" "added${T}server/src/test/java/com/chaekmeokja/acceptance/library/Lib01Test.java${T}"
check "새 인수 테스트 지원 코드" gate "인수 테스트" "" "added${T}server/src/test/java/com/chaekmeokja/acceptance/support/Helper.java${T}"
check "작업 폴더 문서" gate "작업 폴더" "" "added${T}docs/work/2026-12-10-x/intent.md${T}"
check "새 인수 테스트지만 Test.java가 아님" gate "인수 테스트" "" "added${T}server/src/test/java/com/chaekmeokja/acceptance/library/Helper.java${T}"

own=$(printf 'modified\tdocs/work/2026-01-01-x/plan.md\t\n' | bash "$dir/gate-check.sh" "$list" "" "work/2026-01-01-x/api" | head -1)
[ "$own" = "<!-- gate-check: none -->" ] && echo "통과: 자기 작업 브랜치의 plan 수정" || { echo "실패: 자기 작업 브랜치의 plan 수정"; fail=1; }
other=$(printf 'modified\tdocs/work/2026-01-01-x/plan.md\t\n' | bash "$dir/gate-check.sh" "$list" "" "work/2026-09-09-y/api" | head -1)
[ "$other" = "<!-- gate-check: gate -->" ] && echo "통과: 다른 작업 브랜치의 plan 수정" || { echo "실패: 다른 작업 브랜치의 plan 수정"; fail=1; }

exit $fail
