#!/usr/bin/env bash
# PreToolUse(Bash): 머지 문(pr_check)을 에이전트가 스스로 열지 못하게 한다. 막을 때는 exit 2 + stderr(Claude에게 전달됨).
# 에이전트와 사람이 같은 GitHub 계정을 써서 GitHub 쪽에서는 "사람만"을 지킬 수 없다. 그래서 여기서 막는다.
# - 명령에 block-approved가 들어 있음: 승인 라벨은 사람만 붙이고 뗀다(글자만 있어도 막는다. 라벨 이름을 쓸 일이 있으면 사람이 한다)
# - block 라벨 떼기: gh … --remove-label block, gh api -X DELETE …/labels/block, gh label delete|edit block
# - 머지: gh pr merge, gh api -X PUT …/pulls/N/merge. 머지는 pr-check(PR_CHECK_MERGE)나 사람이 웹에서 한다
# - try/ 브랜치에서 PR 열기: 탐색용 브랜치는 PR로 가지 않는다(본 구현은 main에서 새로)
# 스크립트 파일을 만들어 돌리는 길까지 막지는 못한다. 마지막 문은 사람이 보는 PR 라벨이다.
# macOS 기본 bash 3.2에서도 돈다. jq가 없으면 python3로 명령을 뽑는다.

input=$(cat)
if command -v jq >/dev/null 2>&1; then
  cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // empty')
else
  cmd=$(printf '%s' "$input" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("tool_input",{}).get("command",""))' 2>/dev/null)
fi
[ -z "$cmd" ] && exit 0

deny() { echo "$1" >&2; exit 2; }

approved="block""-approved"
case "$cmd" in
  *"$approved"*)
    deny "명령에 $approved 가 들어 있어 막았다. 이 라벨은 사람만 붙이고 뗀다(CONTRIBUTING.md \"머지\"). 사람에게 승인을 부탁한다."
    ;;
esac

# block 라벨 떼기. 쉼표 목록 안(--remove-label warn,block)과 따옴표도 본다. blocked 같은 다른 이름은 지나간다
if printf '%s' "$cmd" | grep -Eq -- "--remove-label[= ]+[\"']?([^\"' ]*,)?block([,\"' ;&|)]|\$)"; then
  deny "block 라벨을 떼는 명령이라 막았다. block은 pr_check와 리뷰가 붙이고, 사람만 뗀다."
fi
if printf '%s' "$cmd" | grep -Eq "labels/block([\"' ;&|?)]|\$)" && printf '%s' "$cmd" | grep -Eqi "(-X|--method)[= ]*DELETE"; then
  deny "block 라벨을 API로 떼는 명령이라 막았다. block은 사람만 뗀다."
fi
if printf '%s' "$cmd" | grep -Eq "gh[[:space:]]+label[[:space:]]+(delete|edit)[[:space:]]+[\"']?block([\"' ;&|]|\$)"; then
  deny "block 라벨 자체를 지우거나 바꾸는 명령이라 막았다."
fi

# 에이전트의 머지. 머지는 pr-check(PR_CHECK_MERGE)가 하거나 사람이 웹에서 한다(브랜치 보호가 없어 손 머지는 문을 건너뛴다)
if printf '%s' "$cmd" | grep -Eq "gh[[:space:]]+pr[[:space:]]+merge"; then
  deny "에이전트는 PR을 머지하지 않는다. pr-check가 통과하면 pr-check가 머지하거나(PR_CHECK_MERGE), 사람이 웹에서 머지한다(CONTRIBUTING.md \"머지\")."
fi
if printf '%s' "$cmd" | grep -Eq "pulls/[0-9]+/merge([\"' ;&|?)]|\$)" && printf '%s' "$cmd" | grep -Eqi "(-X|--method)[= ]*PUT"; then
  deny "API로 PR을 머지하는 명령이라 막았다. 머지는 pr-check나 사람이 한다."
fi

# try/ 브랜치에서 PR 열기
if printf '%s' "$cmd" | grep -Eq "gh[[:space:]]+pr[[:space:]]+create"; then
  if printf '%s' "$cmd" | grep -Eq -- "(--head|-H)[= ]+[\"']?try/"; then
    deny "try/ 브랜치는 탐색용이라 PR을 열지 않는다. Todo로 옮긴 뒤 /work가 main에서 새 브랜치로 한다."
  fi
  dir=$(printf '%s' "$input" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("cwd",""))' 2>/dev/null)
  [ -d "$dir" ] || dir="${CLAUDE_PROJECT_DIR:-$(pwd)}"
  branch=$(git -C "$dir" rev-parse --abbrev-ref HEAD 2>/dev/null)
  case "$branch" in
    try/*) deny "지금 브랜치($branch)가 try/라 PR을 열지 않는다. Todo로 옮긴 뒤 /work가 main에서 새 브랜치로 한다." ;;
  esac
fi
exit 0
