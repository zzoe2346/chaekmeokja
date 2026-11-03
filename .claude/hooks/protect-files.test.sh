#!/usr/bin/env bash
# protect-files.sh 시험. 임시 저장소에 main을 흉내 내고 경우마다 종료 코드를 본다.
# 실행: bash .claude/hooks/protect-files.test.sh
set -u
hook="$(cd "$(dirname "$0")" && pwd)/protect-files.sh"
fail=0
repo=$(mktemp -d); trap 'rm -rf "$repo"' EXIT
cd "$repo" && git init -q && git config user.email t@t && git config user.name t
mig=server/src/main/resources/db/migration
mkdir -p "$mig" && echo "-- v1" > "$mig/V1__init.sql"
git add -A && git commit -qm base && git update-ref refs/remotes/origin/main HEAD
echo "-- v2" > "$mig/V2__next.sql"

run() { # 이름, 기대 종료 코드, 브랜치, 파일
  git checkout -q -B "$3"
  printf '{"tool_input":{"file_path":"%s"}}' "$repo/$4" | CLAUDE_PROJECT_DIR="$repo" bash "$hook" 2>/dev/null
  local got=$?
  [ "$got" -eq "$2" ] && echo "통과: $1" || { echo "실패: $1 (종료 $got, 기대 $2)"; fail=1; }
}
run ".env 편집 → 막음" 2 chore/x .env
run ".env.local 편집 → 막음" 2 chore/x .env.local
run ".env.example 편집 → 허용" 0 chore/x .env.example
run "main에 있는 마이그레이션 편집 → 막음" 2 feat/x "$mig/V1__init.sql"
run "아직 main에 없는 마이그레이션 → 허용" 0 feat/x "$mig/V2__next.sql"
run "그 밖의 파일 → 허용" 0 feat/x docs/work/2026-01-01-x/spec.md
exit $fail
