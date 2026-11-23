#!/usr/bin/env bash
# guard-gates.sh 시험. 명령마다 종료 코드를 본다(2 막음, 0 허용).
# 실행: bash .claude/hooks/guard-gates.test.sh
set -u
hook="$(cd "$(dirname "$0")" && pwd)/guard-gates.sh"
fail=0
repo=$(mktemp -d); trap 'rm -rf "$repo"' EXIT
git -C "$repo" init -q && git -C "$repo" -c user.email=t@t -c user.name=t commit -q --allow-empty -m base
ok_label="block""-approved"

run() { # 이름, 기대 종료 코드, 브랜치, 명령
  git -C "$repo" checkout -q -B "$3"
  python3 -c 'import json,sys; print(json.dumps({"cwd": sys.argv[1], "tool_input": {"command": sys.argv[2]}}))' "$repo" "$4" \
    | CLAUDE_PROJECT_DIR="$repo" bash "$hook" 2>/dev/null
  local got=$?
  [ "$got" -eq "$2" ] && echo "통과: $1" || { echo "실패: $1 (종료 $got, 기대 $2)"; fail=1; }
}
run "승인 라벨 붙이기 → 막음" 2 chore/x "gh pr edit 12 --add-label $ok_label"
run "승인 라벨 API로 붙이기 → 막음" 2 chore/x "gh api repos/o/r/issues/12/labels -f 'labels[]=$ok_label'"
run "승인 라벨 떼기 → 막음" 2 chore/x "gh pr edit 12 --remove-label $ok_label"
run "block 떼기 → 막음" 2 chore/x "gh pr edit 12 --remove-label block"
run "block 떼기(따옴표) → 막음" 2 chore/x "gh pr edit 12 --remove-label \"block\""
run "block 떼기(쉼표 목록) → 막음" 2 chore/x "gh issue edit 12 --remove-label warn,block"
run "block 떼기(= 꼴) → 막음" 2 chore/x "gh pr edit 12 --remove-label=block && echo ok"
run "block API로 떼기 → 막음" 2 chore/x "gh api -X DELETE repos/o/r/issues/12/labels/block"
run "block 라벨 지우기 → 막음" 2 chore/x "gh label delete block --yes"
run "block 붙이기 → 허용" 0 chore/x "gh pr edit 12 --add-label block"
run "다른 라벨 떼기(blocked) → 허용" 0 chore/x "gh pr edit 12 --remove-label blocked"
run "warn 떼기 → 허용" 0 chore/x "gh pr edit 12 --remove-label warn"
run "try/ 브랜치에서 PR 열기 → 막음" 2 try/SEO-1 "gh pr create --draft --title x --body y"
run "--head try/ 로 PR 열기 → 막음" 2 chore/x "gh pr create --head try/SEO-1 --title x"
run "보통 브랜치에서 PR 열기 → 허용" 0 chore/x "gh pr create --title 'chore: x (SEO-1)' --body y"
run "try/ 브랜치에서 다른 명령 → 허용" 0 try/SEO-1 "git push -u origin try/SEO-1"
run "gh pr merge → 막음" 2 chore/x "gh pr merge 12 --squash"
run "API로 머지 → 막음" 2 chore/x "gh api -X PUT repos/o/r/pulls/12/merge -f merge_method=squash"
run "PR 머지 상태 읽기 → 허용" 0 chore/x "gh api repos/o/r/pulls/12/merge"
run "PR 보기 → 허용" 0 chore/x "gh pr view 12 --json mergeable"
run "그 밖의 명령 → 허용" 0 chore/x "git status"
exit $fail
