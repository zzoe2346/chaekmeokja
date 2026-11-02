#!/usr/bin/env bash
# PR의 바뀐 파일에 .github/review-depth.txt 규칙을 대어 리뷰 깊이를 계산하고, PR 코멘트용 마크다운을 출력한다.
# 입력(stdin): 파일마다 한 줄 "상태<TAB>더한 줄<TAB>지운 줄<TAB>경로" (GitHub API pulls/{n}/files)
# 인자: $1 규칙 파일, $2 PR 설명에 적힌 리뷰 깊이 줄(없으면 빈 값),
#       $3 인수 테스트 변경이 @Tag("pending") 삭제뿐이면 tag-only (acceptance-lock.sh가 판정, 없으면 빈 값)
# 출력 첫 줄은 <!-- review-depth: read|test|skim -->. 워크플로가 이 줄로 라벨을 고른다.
# macOS 기본 bash 3.2에서도 돈다(로컬에서 돌려 보기 위해).

rules_file="$1"
declared_line="$2"
acceptance_tag_only="${3:-}"
acceptance_root="server/src/test/java/com/chaekmeokja/acceptance/"
size_limit=400   # 테스트·문서를 뺀 변경 줄 수. /pr 스킬의 "나누자" 기준과 같다

rank() { case "$1" in skim) echo 1;; test) echo 2;; read) echo 3;; gate) echo 4;; *) echo 0;; esac; }
name() { case "$1" in skim) echo "훑기";; test) echo "테스트로 확인";; read) echo "직접 읽기";; gate) echo "직접 읽기(관문 수정)";; esac; }
look() {
  case "$1" in
    skim) echo "바뀐 파일 목록, 범위 밖 변경 여부(30초)";;
    test) echo "PR 요약, 안전 근거, reviewer 결과(1~2분)";;
    read|gate) echo "코드 전부, 머지 전에 설명 확인";;
  esac
}

rule_depths=(); rule_pats=(); rule_reasons=()
while read -r depth pat reason; do
  case "$depth" in ''|'#'*) continue;; esac
  rule_depths+=("$depth"); rule_pats+=("$pat"); rule_reasons+=("$reason")
done < "$rules_file"

overall=skim
rows=""
unmatched=""
counted=0
while IFS=$'\t' read -r status adds dels path; do
  [ -z "$path" ] && continue
  best=""; best_reason=""
  i=0
  while [ $i -lt ${#rule_pats[@]} ]; do
    # 패턴은 따옴표 없이 써야 glob으로 맞춘다
    if [[ "$path" == ${rule_pats[$i]} ]] && [ "$(rank "${rule_depths[$i]}")" -gt "$(rank "$best")" ]; then
      best="${rule_depths[$i]}"; best_reason="${rule_reasons[$i]}"
    fi
    i=$((i + 1))
  done
  # 구현 PR이 인수 테스트에서 @Tag("pending")만 뗐으면 관문을 바꾼 것이 아니다. 그 사실은 acceptance-lock이 기계로 확인했다.
  # 그래서 그 파일은 테스트로 확인으로 낮춘다. 다른 줄이 하나라도 바뀌었으면 tag-only가 오지 않아 gate 그대로다
  if [ "$acceptance_tag_only" = tag-only ] && [ "$status" = modified ] && [[ "$path" == "$acceptance_root"* ]]; then
    best=test; best_reason='`@Tag("pending")` 삭제뿐(acceptance-lock 확인)'
  fi
  # 머지된 마이그레이션은 새 버전 파일로만 바꾼다(server/CLAUDE.md). 추가가 아닌 변경은 관문 수정이다
  if [[ "$path" == server/src/main/resources/db/migration/V*.sql ]] && [ "$status" != "added" ]; then
    best=gate; best_reason="머지된 마이그레이션 수정($status)"
  fi
  if [ -z "$best" ]; then
    best=test; best_reason="규칙 없음"
    unmatched="${unmatched}- \`$path\`"$'\n'
  fi
  [ "$(rank "$best")" -gt "$(rank "$overall")" ] && overall="$best"
  rows="${rows}$(rank "$best")"$'\t'"| $(name "$best") | \`$path\` | $best_reason |"$'\n'
  case "$path" in
    *.md|*/src/test/*|*/tests/*|*Test.java|*_test.py|test_*.py) ;;
    *) counted=$((counted + adds + dels));;
  esac
done

size_note=""
if [ "$counted" -gt "$size_limit" ] && [ "$(rank "$overall")" -lt 3 ]; then
  case "$overall" in skim) overall=test;; test) overall=read;; esac
  size_note="테스트·문서를 뺀 변경이 ${counted}줄이라(${size_limit}줄 초과) 한 단계 올렸어요. 나눌 수 있는지도 봐 주세요."
fi

# PR 설명의 "**리뷰 깊이**: ..." 줄. 템플릿 그대로(셋 다 남음)면 적지 않은 것으로 본다
declared=""
n=0
case "$declared_line" in *"직접 읽기"*) declared=read; n=$((n + 1));; esac
case "$declared_line" in *"테스트로 확인"*) declared=test; n=$((n + 1));; esac
case "$declared_line" in *"훑기"*) declared=skim; n=$((n + 1));; esac
[ "$n" -ne 1 ] && declared=""

label="$overall"; [ "$overall" = gate ] && label=read
echo "<!-- review-depth: $label -->"
echo "## 리뷰 깊이: $(name "$overall")"
echo
echo "**볼 것**: $(look "$overall")"
echo
if [ -z "$declared" ]; then
  echo "> PR 설명에 리뷰 깊이가 적혀 있지 않아요. 위 깊이를 따라요."
elif [ "$(rank "$declared")" -lt "$(rank "$label")" ]; then
  echo "> ⚠️ PR 설명에 적은 깊이는 **$(name "$declared")**인데, 규칙으로 계산하면 더 깊어요. **위 깊이를 따라요.**"
elif [ "$(rank "$declared")" -gt "$(rank "$label")" ]; then
  echo "> PR 설명에 적은 깊이(**$(name "$declared")**)가 규칙보다 깊어요. PR 설명을 따라요."
else
  echo "> PR 설명에 적은 깊이와 같아요."
fi
[ -n "$size_note" ] && { echo; echo "> $size_note"; }
echo
echo "<details><summary>파일별 판정</summary>"
echo
echo "| 깊이 | 파일 | 이유 |"
echo "| --- | --- | --- |"
printf '%s' "$rows" | sort -t$'\t' -k1,1nr -s | cut -f2-
echo
echo "</details>"
if [ -n "$unmatched" ]; then
  echo
  echo "**규칙에 없는 파일**(테스트로 확인으로 봤어요). 자주 바뀌는 곳이면 \`.github/review-depth.txt\`에 규칙을 더해 주세요."
  echo
  printf '%s' "$unmatched"
fi
echo
echo "<sub>규칙: \`.github/review-depth.txt\` · 기준: \`docs/dev/git.md\` \"리뷰 깊이\"</sub>"
