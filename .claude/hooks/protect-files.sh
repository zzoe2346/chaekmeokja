#!/usr/bin/env bash
# PreToolUse(Edit|Write): 고치면 안 되는 파일을 막는다.
# - .env, .env.* (.env.example 제외): 비밀 값
# - main에 이미 들어간 Flyway 마이그레이션: 적용된 스키마 기록이라 새 버전 파일로만 바꾼다
set -euo pipefail

file=$(jq -r '.tool_input.file_path // empty')
[ -z "$file" ] && exit 0

root="${CLAUDE_PROJECT_DIR:-$(git rev-parse --show-toplevel 2>/dev/null || pwd)}"
rel="${file#"$root"/}"
name=$(basename "$rel")

deny() {
  jq -n --arg r "$1" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $r}}'
  exit 0
}

if [[ "$name" == ".env" || ( "$name" == .env.* && "$name" != ".env.example" ) ]]; then
  deny "$rel 은 비밀 값 파일이라 고치지 않는다. 예시 값은 .env.example에 쓴다."
fi

if [[ "$rel" == server/src/main/resources/db/migration/V*.sql ]]; then
  if git -C "$root" cat-file -e "origin/main:$rel" 2>/dev/null; then
    deny "$rel 은 main에 들어간 마이그레이션이라 고치지 않는다. 새 버전 파일(V다음번호__설명.sql)을 만든다 (server/CLAUDE.md)."
  fi
fi

exit 0
