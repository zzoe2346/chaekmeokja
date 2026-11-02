#!/usr/bin/env bash
# "계획 없이 코드 없음"과 "머지한 작업은 고치지 않음" 검사 (ADR 0024, WF-03·04).
#
# 1. 머지한 작업 폴더의 intent.md·spec.md(main에 있는 것)를 고치거나 지우거나 옮기면 실패한다. 브랜치와 상관없다.
# 2. work/<폴더>/<층> 브랜치가 코드(server/src/main, worker/, ios/)를 바꾸면
#    - main의 docs/work/<폴더>/plan.md에 증명 절이 있어야 하고("아직 계획 없음"은 안 된다)
#    - 그 폴더 spec이 선언한 기능 ID(P-, 앱 확인 제외)마다 그 ID로 시작하는 @DisplayName의 인수 테스트가
#      main에 있어야 한다. tests 층을 먼저 머지해야 구현 층이 들어간다.
#      AI가 구현을 보고 테스트를 휘게 하는 길을 막는다(사람은 tests 층 코드를 읽지 않는다).
# 3. work/ 브랜치가 아닌데 server/src/main을 바꾸면 실패하지 않고 경고만 남긴다(폴더 없이 하는 일인지는 사람이 본다).
#
# 인자: $1 PR 브랜치 이름, $2 바뀐 파일 목록(git diff --name-status 출력), $3 main을 읽을 git 참조(기본 origin/main)
# 출력: 요약 마크다운. 실패하면 종료 코드 1.
# macOS 기본 bash 3.2에서도 돈다(로컬에서 돌려 보기 위해).

branch="$1"; changed="$2"; ref="${3:-origin/main}"
fail=0

echo "## 계획 없이 코드 없음"
echo

# 1. 머지한 작업 폴더의 intent·spec
while IFS=$'\t' read -r status path newpath; do
  [ -z "$status" ] && continue
  case "$status" in A) continue;; esac
  case "$path" in
    docs/work/[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]-*/intent.md|docs/work/[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]-*/spec.md)
      if git cat-file -e "$ref:$path" 2>/dev/null; then
        echo "- \`$path\`: 머지한 작업이라 고치지 않아요($status). 바꾸려면 새 작업 폴더를 만들어요."
        fail=1
      fi;;
  esac
done < "$changed"

# 코드: server/src/main, worker, ios 아래의 문서(.md)가 아닌 파일
code=$(cut -f2- "$changed" | tr '\t' '\n' | grep -E '^(server/src/main/|worker/|ios/)' | grep -vE '\.md$' || true)

case "$branch" in
  work/*/*) ;;
  *)
    if [ -n "$code" ]; then
      echo "> 작업 폴더 브랜치(\`work/<폴더>/<층>\`)가 아닌데 코드를 바꿨어요. 폴더 없이 하는 일(문서 오타, 주석, 도구 손질, 의존성 패치)인지 확인해 주세요."
    else
      echo "작업 폴더 브랜치가 아니고 코드도 바꾸지 않았어요."
    fi
    exit $fail;;
esac
folder="${branch#work/}"; folder="${folder%%/*}"

if [ -z "$code" ]; then
  echo "\`$folder\`: 코드를 바꾸지 않았어요."
  exit $fail
fi

# 승인된 plan(증명 절 있음)과, 그 spec이 선언한 ID의 인수 테스트가 main에 먼저 있는지는 plan-check.py --ready가 본다
python3 "$(cd "$(dirname "$0")" && pwd)/plan-check.py" --ready "$ref" "$folder" || exit 1
exit $fail
