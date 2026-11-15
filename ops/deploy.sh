#!/usr/bin/env bash
# 운영 배포(docs/dev/ops.md "띄우기"). ops/ 에서 `./deploy.sh`(= up -d --build) 또는 `./deploy.sh <compose 인자>`.
# 이미지 태그를 폴더마다 그 폴더를 바꾼 마지막 커밋으로 정한다. 바뀌지 않은 서비스는 Compose가 다시 띄우지 않는다.
set -euo pipefail
cd "$(dirname "$0")"
# 커밋하지 않은 변경이 있으면 옛 커밋 태그로 다른 내용이 빌드된다. 막는다
if [ -n "$(git status --porcelain -- ../server ../worker)" ]; then
  echo "server/ 또는 worker/에 커밋하지 않은 변경이 있다. 커밋하거나 되돌린 뒤 다시 한다" >&2
  exit 1
fi
SERVER_TAG=$(git log -1 --format=%h -- ../server)
WORKER_TAG=$(git log -1 --format=%h -- ../worker)
export SERVER_TAG WORKER_TAG
echo "server=$SERVER_TAG worker=$WORKER_TAG"
if [ "$#" -eq 0 ]; then
  set -- up -d --build
fi
exec docker compose "$@"
