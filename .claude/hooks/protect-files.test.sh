#!/usr/bin/env bash
# protect-files.sh 시험 (ADR 0024, WF-03). 임시 저장소에 main을 흉내 내고 경우마다 종료 코드를 본다.
# 실행: bash .claude/hooks/protect-files.test.sh
set -u
hook="$(cd "$(dirname "$0")" && pwd)/protect-files.sh"
fail=0
repo=$(mktemp -d); trap 'rm -rf "$repo"' EXIT
cd "$repo" && git init -q && git config user.email t@t && git config user.name t
mkdir -p docs/work/2026-01-01-x && for f in intent spec plan; do echo "# $f" > "docs/work/2026-01-01-x/$f.md"; done
git add -A && git commit -qm base && git update-ref refs/remotes/origin/main HEAD
mkdir -p docs/work/2026-02-01-new && echo "# new" > docs/work/2026-02-01-new/spec.md

run() { # 이름, 기대 종료 코드, 브랜치, 파일
  git checkout -q -B "$3"
  printf '{"tool_input":{"file_path":"%s"}}' "$repo/$4" | CLAUDE_PROJECT_DIR="$repo" bash "$hook" 2>/dev/null
  local got=$?
  [ "$got" -eq "$2" ] && echo "통과: $1" || { echo "실패: $1 (종료 $got, 기대 $2)"; fail=1; }
}
run "main에 있는 intent 편집 → 막음" 2 work/2026-01-01-x/api docs/work/2026-01-01-x/intent.md
run "main에 있는 spec 편집 → 막음" 2 work/2026-01-01-x/api docs/work/2026-01-01-x/spec.md
run "같은 폴더 브랜치에서 plan 편집 → 허용" 0 work/2026-01-01-x/api docs/work/2026-01-01-x/plan.md
run "다른 브랜치에서 plan 편집 → 막음" 2 work/2026-09-09-y/intent docs/work/2026-01-01-x/plan.md
run "아직 main에 없는 새 폴더 spec → 허용" 0 work/2026-02-01-new/spec docs/work/2026-02-01-new/spec.md
run "템플릿 편집 → 허용" 0 chore/x docs/work/_template/intent.md
# worktree: 본 체크아웃을 CLAUDE_PROJECT_DIR로 두고 worktree 안의 파일을 고친다
git checkout -q -B main && git worktree add -q -b work/2026-09-09-z/api "$repo/wt" >/dev/null 2>&1
printf '{"tool_input":{"file_path":"%s"}}' "$repo/wt/docs/work/2026-01-01-x/spec.md" | CLAUDE_PROJECT_DIR="$repo" bash "$hook" 2>/dev/null
[ $? -eq 2 ] && echo "통과: worktree 안의 머지된 spec 편집 → 막음" || { echo "실패: worktree 안의 머지된 spec 편집 → 막음"; fail=1; }
printf '{"tool_input":{"file_path":"%s"}}' "$repo/wt/docs/work/2026-01-01-x/plan.md" | CLAUDE_PROJECT_DIR="$repo" bash "$hook" 2>/dev/null
[ $? -eq 2 ] && echo "통과: worktree의 다른 작업 브랜치에서 plan 편집 → 막음" || { echo "실패: worktree의 다른 작업 브랜치에서 plan 편집 → 막음"; fail=1; }
exit $fail
