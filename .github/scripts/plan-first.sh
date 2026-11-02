#!/usr/bin/env bash
# "계획 없이 코드 없음" 검사 (ADR 0024, WF-04).
# work/<폴더>/<층> 브랜치가 server/, worker/, ios/를 바꾸면, main에 docs/work/<폴더>/plan.md가 있고
# 그 plan에 층 계획이나 증명 절이 있어야 한다(옮겨 온 "아직 계획이 없다" plan으로는 코드를 넣을 수 없다).
#
# 인자: $1 PR 브랜치 이름, $2 바뀐 파일 목록 파일(한 줄에 하나), $3 main의 plan.md를 읽을 git 참조(기본 origin/main)
# 출력: 요약 마크다운. 실패하면 종료 코드 1.
# macOS 기본 bash 3.2에서도 돈다(로컬에서 돌려 보기 위해).

branch="$1"; changed="$2"; ref="${3:-origin/main}"

echo "## 계획 없이 코드 없음"
echo
case "$branch" in
  work/*/*) ;;
  *) echo "작업 폴더 브랜치(\`work/<폴더>/<층>\`)가 아니라 검사하지 않아요."; exit 0;;
esac
folder="${branch#work/}"; folder="${folder%%/*}"

code=$(grep -E '^(server|worker|ios)/' "$changed" || true)
if [ -z "$code" ]; then
  echo "\`$folder\`: 코드를 바꾸지 않았어요."
  exit 0
fi

plan="docs/work/$folder/plan.md"
if ! text=$(git show "$ref:$plan" 2>/dev/null); then
  echo "\`$folder\`의 코드를 바꿨는데 main에 \`$plan\`이 없어요. intent → spec → plan 층을 먼저 머지해요."
  exit 1
fi
if ! printf '%s\n' "$text" | grep -qE '^#+ (층과 바꿀 파일|증명)'; then
  echo "main의 \`$plan\`에 층 계획이나 증명 절이 없어요. plan 층을 먼저 머지해요."
  exit 1
fi
echo "\`$folder\`: main에 승인된 \`$plan\`이 있어요."
