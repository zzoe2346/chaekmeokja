#!/usr/bin/env bash
# "계획 없이 코드 없음"과 "머지한 작업은 고치지 않음" 검사 (ADR 0024, WF-03·04).
#
# 1. 머지한 작업 폴더의 intent.md·spec.md(main에 있는 것)를 고치거나 지우거나 옮기면 실패한다. 브랜치와 상관없다.
# 2. work/<폴더>/<층> 브랜치가 코드(server/src/main, worker/, ios/)를 바꾸면
#    - main의 docs/work/<폴더>/plan.md 증명 표에 데이터 행이 있어야 하고(템플릿 그대로나 "아직 계획 없음"은 안 된다)
#    - 그 증명 표의 테스트 클래스가 main에 모두 있어야 한다. tests 층을 먼저 머지해야 구현 층이 들어간다.
#      AI가 구현을 보고 테스트를 휘게 하는 길을 막는다(사람은 tests 층 코드를 읽지 않는다).
# 3. work/ 브랜치가 아닌데 server/src/main을 바꾸면 실패하지 않고 경고만 남긴다(폴더 없이 하는 일인지는 사람이 본다).
#
# 인자: $1 PR 브랜치 이름, $2 바뀐 파일 목록(git diff --name-status 출력), $3 main을 읽을 git 참조(기본 origin/main)
# 출력: 요약 마크다운. 실패하면 종료 코드 1.
# macOS 기본 bash 3.2에서도 돈다(로컬에서 돌려 보기 위해).

branch="$1"; changed="$2"; ref="${3:-origin/main}"
acceptance="server/src/test/java/com/chaekmeokja/acceptance/"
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

plan="docs/work/$folder/plan.md"
if ! text=$(git show "$ref:$plan" 2>/dev/null); then
  echo "\`$folder\`의 코드를 바꿨는데 main에 \`$plan\`이 없어요. intent → spec → plan 층을 먼저 머지해요."
  exit 1
fi

# 증명 표: 머리글에 ID와 테스트가 있는 표의 데이터 행에서 테스트 클래스 이름
classes=$(printf '%s\n' "$text" | awk -F'|' '
  /^\|/ {
    if (!inh) { inh=1; idc=0; tc=0; for (i=2;i<NF;i++) { h=$i; gsub(/^ +| +$/,"",h); if (h=="ID") idc=i; if (h=="테스트") tc=i }; next }
    if ($0 ~ /^\|[ :|-]+\|$/) next
    if (idc && tc) print $tc
    next }
  { inh=0 }' | grep -oE '[A-Z][A-Za-z0-9_]*Test' | sort -u)
if [ -z "$classes" ]; then
  echo "main의 \`$plan\` 증명 표에 테스트 행이 없어요. 증명을 채운 plan 층을 먼저 머지해요."
  exit 1
fi

missing=""
for c in $classes; do
  git ls-tree -r --name-only "$ref" -- "$acceptance" | grep -q "/$c\.java$" || missing="$missing $c"
done
if [ -n "$missing" ]; then
  echo "\`$folder\`의 구현 층인데 증명 표의 테스트가 main에 아직 없어요:$missing"
  echo "tests 층을 먼저 머지하고 \`gh stack sync\`로 이 층을 다시 올려요."
  exit 1
fi
echo "\`$folder\`: main에 승인된 plan과 그 증명 테스트가 있어요."
exit $fail
