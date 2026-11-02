#!/usr/bin/env bash
# PR의 바뀐 파일에 .github/gate-paths.txt 목록을 대어 관문 파일을 찾고, PR 코멘트용 마크다운을 출력한다.
# 입력(stdin): 파일마다 한 줄 "상태<TAB>경로<TAB>옛 경로" (GitHub API pulls/{n}/files. 옛 경로는 renamed일 때만, 아니면 빈 값)
# 인자: $1 목록 파일,
#       $2 인수 테스트 변경이 @Tag("pending") 삭제뿐이면 tag-only (acceptance-lock.sh가 판정, 없으면 빈 값)
#       $3 PR 브랜치 이름(없으면 빈 값). work/<폴더>/* 브랜치가 자기 폴더의 plan.md를 고친 것은 관문으로 보지 않는다
#          (구현이 계획에서 벗어나면 같은 커밋에서 plan을 갱신한다. 그 층이 통째로 관문이 되지 않게. reviewer가 벗어난 것을 본다)
# 출력 첫 줄은 <!-- gate-check: gate|none -->. 워크플로가 이 줄로 라벨을 붙이거나 뗀다.
# macOS 기본 bash 3.2에서도 돈다(로컬에서 돌려 보기 위해).

list_file="$1"
acceptance_tag_only="${2:-}"
branch="${3:-}"
own_folder=""
case "$branch" in work/*/*) own_folder="${branch#work/}"; own_folder="${own_folder%%/*}";; esac
acceptance_root="server/src/test/java/com/chaekmeokja/acceptance/"

pats=(); reasons=()
while read -r pat reason; do
  case "$pat" in ''|'#'*) continue;; esac
  pats+=("$pat"); reasons+=("$reason")
done < "$list_file"

rows=""
match() {
  local p="$1" i=0
  [ -z "$p" ] && return 1
  while [ $i -lt ${#pats[@]} ]; do
    # 패턴은 따옴표 없이 써야 glob으로 맞춘다
    if [[ "$p" == ${pats[$i]} ]]; then hit="${reasons[$i]}"; return 0; fi
    i=$((i + 1))
  done
  return 1
}

while IFS=$'\t' read -r status path old; do
  [ -z "$path" ] && continue
  hit=""
  # 이름을 바꾼 파일은 옛 경로도 본다. 관문 밖으로 옮기는 것도 관문을 바꾸는 것이다
  match "$path" || { match "$old" && hit="$hit(옛 경로 \`$old\`)"; }
  # 구현 PR이 인수 테스트에서 @Tag("pending")만 뗐으면 관문을 바꾼 것이 아니다. 그 사실은 acceptance-lock이 기계로 확인했다.
  # 다른 줄이 하나라도 바뀌었으면 tag-only가 오지 않아 관문 그대로다
  if [ "$acceptance_tag_only" = tag-only ] && [ "$status" = modified ] && [[ "$path" == "$acceptance_root"* ]]; then
    hit=""
  fi
  # 새 인수 테스트 파일 추가는 관문이 아니다(ADR 0024). 사람은 plan.md 증명 표를 이미 승인했다. support/는 그대로 관문이다
  if [ "$status" = added ] && [[ "$path" == "$acceptance_root"*/*Test.java ]] && [[ "$path" != "${acceptance_root}support/"* ]]; then
    hit=""
  fi
  if [ -n "$own_folder" ] && [ "$path" = "docs/work/$own_folder/plan.md" ] && [ "$status" = modified ]; then
    hit=""
  fi
  # 머지된 마이그레이션은 새 버전 파일로만 바꾼다(server/CLAUDE.md). 추가가 아닌 변경은 관문이다
  if { [[ "$path" == server/src/main/resources/db/migration/V*.sql ]] || [[ "$old" == server/src/main/resources/db/migration/V*.sql ]]; } && [ "$status" != "added" ]; then
    hit="머지된 마이그레이션 수정($status)"
  fi
  [ -n "$hit" ] && rows="${rows}| \`$path\` | $hit |"$'\n'
done

if [ -z "$rows" ]; then
  echo "<!-- gate-check: none -->"
  echo "## 관문 파일 없음"
  echo
  echo "이 PR은 관문 파일을 바꾸지 않아요. 그 밖의 위험은 reviewer가 \`docs/dev/risk.md\`로 판단한 라벨을 봐 주세요."
else
  echo "<!-- gate-check: gate -->"
  echo "## 위험:관문"
  echo
  echo "기준을 정하는 파일이 바뀌었어요. 코드 전부를 읽고 기준이 느슨해진 곳이 없는지 봐 주세요."
  echo
  echo "| 파일 | 이유 |"
  echo "| --- | --- |"
  printf '%s' "$rows"
fi
echo
echo "<sub>목록: \`.github/gate-paths.txt\`(main) · 기준: \`docs/dev/git.md\` \"리뷰와 머지\"</sub>"
