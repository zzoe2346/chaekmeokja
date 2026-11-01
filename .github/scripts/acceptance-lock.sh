#!/usr/bin/env bash
# "인수 테스트 불변" 검사. 머지된 인수 테스트는 잠긴 명세라, PR이 바꿀 수 있는 것은 @Tag("pending") 줄을 지우는 것뿐이다
# (docs/dev/git.md "리뷰 깊이"). 그 밖의 변경은 실패하고, 사람이 tests-approved 라벨을 붙이면 같은 내용을 알리고 통과한다.
#
# 인자: $1 기준 커밋, $2 PR 커밋, $3 tests-approved 라벨이 있으면 true
# 출력: 요약 마크다운(stdout). GITHUB_OUTPUT이 있으면 아래를 쓴다.
#   content_changed=true|false  태그 삭제 말고 다른 변경이 있었나("pending은 모두 실패" 검사를 돌릴지)
#   features=<패키지 이름들>     내용이 바뀐 기능 패키지(support가 바뀌면 support도 들어간다)
# macOS 기본 bash 3.2에서도 돈다(로컬에서 돌려 보기 위해).

set -euo pipefail

base="$1"; head="$2"; approved="${3:-false}"
root="server/src/test/java/com/chaekmeokja/acceptance/"

# 지워도 되는 줄: 태그 줄과, 태그를 다 떼면 쓰이지 않게 되는 import
allowed_removal() {
  local line
  line=$(printf '%s' "$1" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
  [ "$line" = '@Tag("pending")' ] || [ "$line" = 'import org.junit.jupiter.api.Tag;' ]
}

feature_of() { local rest="${1#"$root"}"; echo "${rest%%/*}"; }

violations=""
features=""
add_feature() { case " $features " in *" $1 "*) ;; *) features="${features:+$features }$1";; esac; }

while IFS=$'\t' read -r status path newpath; do
  [ -z "$status" ] && continue
  case "$status" in
    M) ;;
    A) violations="$violations\n- \`$path\`: 새 파일"; add_feature "$(feature_of "$path")"; continue;;
    D) violations="$violations\n- \`$path\`: 지운 파일"; add_feature "$(feature_of "$path")"; continue;;
    *) violations="$violations\n- \`$path\` → \`$newpath\`: 이름 바꿈·복사($status)"
       add_feature "$(feature_of "$path")"; add_feature "$(feature_of "${newpath:-$path}")"; continue;;
  esac

  file_bad=""
  while IFS= read -r line; do
    case "$line" in
      'diff '*|'index '*|'--- '*|'+++ '*|'@@'*|'\ No newline'*) continue;;
      +*) file_bad="$file_bad\n  - 더한 줄: \`${line#+}\`";;
      -*) allowed_removal "${line#-}" || file_bad="$file_bad\n  - 지운 줄: \`${line#-}\`";;
    esac
  done < <(git diff -U0 --no-color "$base...$head" -- "$path")

  if [ -n "$file_bad" ]; then
    violations="$violations\n- \`$path\`$file_bad"
    add_feature "$(feature_of "$path")"
  fi
done < <(git diff --name-status -M --no-color "$base...$head" -- "$root")

content_changed=false
[ -n "$violations" ] && content_changed=true
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  echo "content_changed=$content_changed" >> "$GITHUB_OUTPUT"
  echo "features=$features" >> "$GITHUB_OUTPUT"
fi

echo "## 인수 테스트 불변"
echo
if [ -z "$violations" ]; then
  echo "인수 테스트 변경은 \`@Tag(\"pending\")\` 삭제뿐이에요."
  exit 0
fi

if [ "$approved" = "true" ]; then
  echo "\`tests-approved\` 라벨로 통과했어요. 사람이 승인한 인수 테스트 변경:"
else
  echo "인수 테스트가 \`@Tag(\"pending\")\` 삭제 말고도 바뀌었어요. 잠긴 명세라 실패시켜요."
  echo "사람이 검토해 맞으면 PR에 \`tests-approved\` 라벨을 붙여 주세요(AI는 붙이지 않아요)."
fi
printf '%b\n' "$violations"
[ "$approved" = "true" ]
