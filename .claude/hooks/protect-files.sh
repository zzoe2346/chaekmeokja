#!/usr/bin/env bash
# PreToolUse(Edit|Write): 고치면 안 되는 파일을 막는다. 막을 때는 exit 2 + stderr(Claude에게 전달됨).
# - .env, .env.* (.env.example 제외): 비밀 값
# - main에 이미 들어간 Flyway 마이그레이션: 적용된 스키마 기록이라 새 버전 파일로만 바꾼다
# - main에 이미 들어간 작업 폴더의 intent·spec, 다른 브랜치에서 그 plan (ADR 0024)
# macOS 기본 bash 3.2에서도 돈다. jq가 없으면 sed로 경로를 뽑는다.

input=$(cat)
if command -v jq >/dev/null 2>&1; then
  file=$(printf '%s' "$input" | jq -r '.tool_input.file_path // empty')
else
  file=$(printf '%s' "$input" | sed -n 's/.*"file_path"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)
fi
[ -z "$file" ] && exit 0

deny() { echo "$1" >&2; exit 2; }

name=$(basename "$file")
if [ "$name" = ".env" ] || { case "$name" in .env.*) true;; *) false;; esac && [ "$name" != ".env.example" ]; }; then
  deny "$name 은 비밀 값 파일이라 고치지 않는다. 예시 값은 .env.example에 쓴다."
fi

# 심볼릭 링크(macOS /private/var 등)에 흔들리지 않게 실제 경로로 비교한다.
# worktree에서 편집해도 그 파일이 속한 저장소를 기준으로 본다(CLAUDE_PROJECT_DIR는 본 체크아웃을 가리킬 수 있다)
dir0=$(dirname "$file"); while [ ! -d "$dir0" ] && [ "$dir0" != "/" ]; do dir0=$(dirname "$dir0"); done
root=$(git -C "$dir0" rev-parse --show-toplevel 2>/dev/null || echo "${CLAUDE_PROJECT_DIR:-$(pwd)}")
root=$(cd "$root" 2>/dev/null && pwd -P) || exit 0
dir=$(dirname "$file")
[ -d "$dir" ] && file="$(cd "$dir" && pwd -P)/$name"
rel="${file#"$root"/}"

case "$rel" in
  server/src/main/resources/db/migration/V*.sql)
    if git -C "$root" cat-file -e "origin/main:$rel" 2>/dev/null; then
      deny "$rel 은 main에 들어간 마이그레이션이라 고치지 않는다. 새 버전 파일(V다음번호__설명.sql)을 만든다(server/CLAUDE.md). 원격 정보가 낡았을 수 있으니 판단은 git fetch 기준이다."
    fi
    ;;
  docs/work/[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]-*/intent.md|docs/work/[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]-*/spec.md)
    # 작업 폴더는 쌓기만 한다(ADR 0024, WF-03). main에 들어간 intent·spec은 고치지 않고 새 폴더를 만든다
    if git -C "$root" cat-file -e "origin/main:$rel" 2>/dev/null; then
      deny "$rel 은 main에 들어간 작업이라 고치지 않는다. 바꾸려면 /work로 새 작업 폴더를 만든다(docs/work/README.md). 원격 정보가 낡았을 수 있으니 판단은 git fetch 기준이다."
    fi
    ;;
  docs/work/[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]-*/plan.md)
    # plan은 그 작업의 빌드가 끝날 때까지 같은 폴더의 브랜치(work/<폴더>/*)에서만 고친다
    folder="${rel#docs/work/}"; folder="${folder%%/*}"
    branch=$(git -C "$root" rev-parse --abbrev-ref HEAD 2>/dev/null)
    if git -C "$root" cat-file -e "origin/main:$rel" 2>/dev/null; then
      case "$branch" in
        work/"$folder"/*) ;;
        *) deny "$rel 은 main에 들어간 계획이라 이 작업의 브랜치(work/$folder/<층>)에서만 고친다. 지금 브랜치: $branch";;
      esac
    fi
    ;;
esac
exit 0
