#!/usr/bin/env bash
# SessionStart: 작업 전에 알아야 할 환경 상태를 알려 준다.
# - main 브랜치에 있으면 경고 (main에 직접 커밋하지 않는다)
# - Docker가 안 떠 있으면 Testcontainers 테스트를 돌릴 수 없다고 알림
root="${CLAUDE_PROJECT_DIR:-$(pwd)}"
notes=()

branch=$(git -C "$root" branch --show-current 2>/dev/null || true)
if [ "$branch" = "main" ]; then
  notes+=("지금 main 브랜치다. 코드를 고치기 전에 작업 브랜치를 만든다(docs/dev/git.md).")
fi

if ! timeout 3 docker info >/dev/null 2>&1; then
  notes+=("Docker 데몬에 연결되지 않는다. server의 Testcontainers 테스트(./gradlew test)를 돌릴 수 없으니, 서버 작업을 끝낼 때 테스트를 못 돌렸다고 말한다.")
fi

[ ${#notes[@]} -eq 0 ] && exit 0
msg=$(printf '%s\n' "${notes[@]}")
jq -n --arg m "$msg" '{systemMessage: $m, hookSpecificOutput: {hookEventName: "SessionStart", additionalContext: $m}}'
