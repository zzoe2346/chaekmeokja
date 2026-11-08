#!/usr/bin/env bash
# SessionStart: 작업 전에 알아야 할 환경 상태를 알려 준다. stdout은 Claude의 맥락에 들어간다.
# - main 브랜치에 있으면 경고 (main에 직접 커밋하지 않는다)
# - Docker가 안 떠 있으면 Testcontainers 테스트를 돌릴 수 없다고 알림
# macOS에는 timeout 명령이 없을 수 있어 있을 때만 쓴다.
# 세션이 열린 폴더(worktree면 그 worktree)의 브랜치를 본다. CLAUDE_PROJECT_DIR는 본 체크아웃을 가리킬 수 있다.
root=$(git rev-parse --show-toplevel 2>/dev/null || echo "${CLAUDE_PROJECT_DIR:-$(pwd)}")

branch=$(git -C "$root" branch --show-current 2>/dev/null)
if [ "$branch" = "main" ]; then
  echo "지금 main 브랜치다. 코드를 고치기 전에 작업 브랜치를 만든다(docs/dev/git.md)."
fi

if command -v docker >/dev/null 2>&1; then
  if command -v timeout >/dev/null 2>&1; then
    timeout 3 docker info >/dev/null 2>&1; ok=$?
  elif command -v gtimeout >/dev/null 2>&1; then
    gtimeout 3 docker info >/dev/null 2>&1; ok=$?
  else
    docker info >/dev/null 2>&1; ok=$?
  fi
else
  ok=1
fi
if [ "$ok" -ne 0 ]; then
  echo "Docker 데몬에 연결되지 않는다. server의 Testcontainers 테스트(./gradlew test)를 돌릴 수 없으니, 서버 작업을 끝낼 때 테스트를 못 돌렸다고 말한다."
fi
exit 0
