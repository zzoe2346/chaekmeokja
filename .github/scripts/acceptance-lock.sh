#!/usr/bin/env bash
# "인수 테스트 불변" 검사. 머지된 인수 테스트는 잠긴 명세라, PR이 바꿀 수 있는 것은 @Tag("pending") 줄을 지우는 것뿐이다.
# 새 인수 테스트 파일을 더하는 것은 통과한다(ADR 0024: 사람은 plan.md 증명 표를 승인하고, 표와 테스트는 plan-check·spec-auditor가 대조한다).
# 단 acceptance/<기능>/*Test.java만, 그리고 스프링 빈을 만드는 어노테이션이 없을 때만. 컴포넌트 스캔으로 잠긴 테스트의 동작을
# 바꿀 수 있어서다. support/ 아래 새 파일과 그 밖의 새 파일은 예전처럼 위반이다
# (docs/dev/git.md "리뷰와 머지"). 그 밖의 변경은 실패하고, 사람이 tests-approved 라벨을 붙이면 같은 내용을 알리고 통과한다.
#
# 인자: $1 기준 커밋, $2 PR 커밋, $3 tests-approved 라벨이 있으면 true
# 출력: 요약 마크다운(stdout). GITHUB_OUTPUT이 있으면 아래를 쓴다.
#   content_changed=true|false  태그 삭제 말고 다른 변경이 있었나("pending은 모두 실패" 검사를 돌릴지)
#   features=<패키지 이름들>     내용이 바뀐 기능 패키지(support가 바뀌면 support도 들어간다)
# macOS 기본 bash 3.2에서도 돈다(로컬에서 돌려 보기 위해).
#
# 실패해야 할 때 통과하지 않게 한 것:
# - git이 실패하면(커밋을 못 찾음 등) 검사도 실패한다. diff는 파일로 받아 종료 코드를 본다
# - PR이 .gitattributes로 diff를 끄거나 바꿔도(-diff, binary, textconv) 원문 그대로 비교한다(-a, --no-textconv, --no-ext-diff)
# - 한글 경로가 따옴표·8진 이스케이프로 바뀌지 않게 core.quotepath=off
# - 내용이 "-- "로 시작하는 줄이 헤더("--- ")로 오인되지 않게, 헤더는 첫 @@ 앞에서만 건너뛴다

set -euo pipefail

base="$1"; head="$2"; approved="${3:-false}"
root="server/src/test/java/com/chaekmeokja/acceptance/"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

g() { git -c core.quotepath=off "$@"; }

g rev-parse --verify --quiet "$base^{commit}" >/dev/null || { echo "기준 커밋을 찾지 못했어요: $base" >&2; exit 2; }
g rev-parse --verify --quiet "$head^{commit}" >/dev/null || { echo "PR 커밋을 찾지 못했어요: $head" >&2; exit 2; }

# 지워도 되는 줄: 태그 줄과, 태그를 다 떼면 쓰이지 않게 되는 import
allowed_removal() {
  local line
  line=$(printf '%s' "$1" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')
  [ "$line" = '@Tag("pending")' ] || [ "$line" = 'import org.junit.jupiter.api.Tag;' ]
}

feature_of() { local rest="${1#"$root"}"; echo "${rest%%/*}"; }

violations=""
added=""
features=""
add_feature() { case " $features " in *" $1 "*) ;; *) features="${features:+$features }$1";; esac; }
# 테스트 코드(.java)가 바뀌었을 때만 "pending은 모두 실패" 검사를 돌린다. 문서(.md 등) 변경은 위반이지만 그 검사와 상관없다
java_changed=false

g diff --name-status -M --no-color "$base...$head" -- "$root" > "$work/files"

while IFS=$'\t' read -r status path newpath; do
  [ -z "$status" ] && continue
  case "$status" in
    M) ;;
    A)
      add_feature "$(feature_of "$path")"
      case "$path" in
        "${root}support/"*) violations="$violations\n- \`$path\`: 지원 코드의 새 파일"; case "$path" in *.java) java_changed=true;; esac; continue;;
        "$root"*/*Test.java) ;;
        *) violations="$violations\n- \`$path\`: 테스트 클래스(*Test.java)가 아닌 새 파일"; continue;;
      esac
      if g show "$head:$path" | grep -qE '@(Component|Configuration|TestConfiguration|Bean|Primary|MockitoBean|MockBean|SpyBean|Service|Repository|RestController|Controller)\b'; then
        violations="$violations\n- \`$path\`: 새 테스트에 스프링 빈 어노테이션이 있음"
      else
        added="$added\n- \`$path\`"
        java_changed=true
      fi
      continue;;
    D) violations="$violations\n- \`$path\`: 지운 파일"
       case "$path" in *.java) add_feature "$(feature_of "$path")"; java_changed=true;; esac
       continue;;
    *) violations="$violations\n- \`$path\` → \`$newpath\`: 이름 바꿈·복사·종류 바뀜($status)"
       add_feature "$(feature_of "$path")"; add_feature "$(feature_of "${newpath:-$path}")"; java_changed=true; continue;;
  esac

  case "$path" in *.java) ;; *)
    violations="$violations\n- \`$path\`: 테스트가 아닌 파일이 바뀜"; continue;;
  esac
  g diff -a --no-textconv --no-ext-diff -U0 --no-color "$base...$head" -- "$path" > "$work/diff"
  file_bad=""
  in_hunk=false
  while IFS= read -r line; do
    if [ "$in_hunk" = false ]; then
      case "$line" in
        '@@'*) in_hunk=true;;
        'Binary files'*|'GIT binary patch'*) file_bad="$file_bad\n  - 바이너리로 비교됨";;
        'old mode'*) file_bad="$file_bad\n  - 파일 권한이 바뀜";;
      esac
      continue
    fi
    case "$line" in
      '@@'*) ;;
      '\ No newline'*) ;;
      +*) file_bad="$file_bad\n  - 더한 줄: \`${line#+}\`";;
      -*) allowed_removal "${line#-}" || file_bad="$file_bad\n  - 지운 줄: \`${line#-}\`";;
    esac
  done < "$work/diff"
  # M인데 hunk도 위 표시도 없으면 무엇이 바뀌었는지 모르므로 변경으로 본다
  if [ "$in_hunk" = false ] && [ -z "$file_bad" ]; then
    file_bad="\n  - 내용 말고 다른 것이 바뀜"
  fi

  if [ -n "$file_bad" ]; then
    violations="$violations\n- \`$path\`$file_bad"
    add_feature "$(feature_of "$path")"
    java_changed=true
  fi
done < "$work/files"

content_changed=$java_changed
if [ -n "${GITHUB_OUTPUT:-}" ]; then
  echo "content_changed=$content_changed" >> "$GITHUB_OUTPUT"
  echo "features=$features" >> "$GITHUB_OUTPUT"
fi

echo "## 인수 테스트 불변"
echo
if [ -n "$added" ]; then
  echo "새 인수 테스트(plan.md 증명 표와 대조는 plan-check):"
  printf '%b\n' "$added"
  echo
fi
if [ -z "$violations" ]; then
  echo "머지된 인수 테스트의 변경은 \`@Tag(\"pending\")\` 삭제뿐이에요."
  exit 0
fi

if [ "$approved" = "true" ]; then
  echo "\`tests-approved\` 라벨로 통과했어요. 사람이 승인한 인수 테스트 변경:"
else
  echo "인수 테스트가 \`@Tag(\"pending\")\` 삭제 말고도 바뀌었어요. 잠긴 명세라 실패시켜요."
  echo "사람이 검토해 맞으면 PR에 \`tests-approved\` 라벨을 붙여 주세요(AI는 붙이지 않아요). 라벨은 다음 푸시 때 떨어져요."
fi
printf '%b\n' "$violations"
[ "$approved" = "true" ]
