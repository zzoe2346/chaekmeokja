#!/bin/sh
# docs/common/openapi.yaml을 iOS APIClient 패키지 사본으로 복사한다.
# 빌드 플러그인은 타깃 폴더 안의 openapi.yaml만 읽는다(docs/work/2026-11-08-ios-api-client/spec.md "문서 사본").
set -eu
cd "$(dirname "$0")/.."
cp docs/common/openapi.yaml ios/Packages/APIClient/Sources/APIClient/openapi.yaml
