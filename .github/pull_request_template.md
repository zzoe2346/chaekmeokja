<!-- 본문은 squash 커밋 본문이 된다. 40줄 안쪽으로 쓰고, 이 안내 주석들은 지우고 올린다. Stack 줄만 남긴다 -->
<!-- Stack: <n>/<전체> · Plan: docs/work/<폴더>/plan.md Units <번호> · IDs: <Done when> -->
Linear: Fixes SEO-<n> <!-- 스택의 아래 층은 Part of SEO-<n>. 이슈가 없으면 이 줄을 지운다 -->

## Why

<!-- 1~3문장. 무엇이 안 됐고, 이 PR이 무엇을 동작하게 하나. 이 방법을 고른 이유와 약점이 있으면 -->

## What changed

<!-- 1~3불릿, 또는 가장 작은 그림 하나(호출 트리, 모양을 보이는 diff, 의사코드). 파일별 목록은 쓰지 않는다 -->

## Evidence

<!-- 구현 전에 실패한 테스트 → 통과한 출력. 확인 명령(./gradlew test 등) 출력. 화면이면 스크린샷 -->

## Verify

<!-- 이 층이 맡은 spec Verify ID마다 한 줄: V<번호> — 테스트 이름 — 넣은 것 / 확인한 것. 작업 폴더 없이 하는 PR이면 이 절을 지운다 -->

## Review focus

- Reversible: <!-- yes / no. no면 이유와 영향 범위(마이그레이션, API 계약, 데이터 삭제) -->
- Risk decisions: none <!-- 작업 폴더의 PR이면 이 층의 fixed·kept 수와 report.md 링크. 판단은 report.md에만 쓴다. 폴더 없는 PR이면 Verify 밖 위험마다: 파일:줄 — 질문 — 답 -->
- Changed expectations: none <!-- 기대값을 바꾸거나 지운 테스트와 이유. 준비 줄만 고쳤으면 그 아래 Changed setup: 한 줄 -->
<!-- 작업 폴더의 PR이면 spec에 없이 정한 것과 테스트가 확인하지 않는 것은 docs/work/<폴더>/report.md에 쓴다. 여기 다시 쓰지 않는다 -->
- Unfixed high: none <!-- 고치지 않은 리뷰 "높음"이 있으면 none 대신 파일:줄 — 이유(/ship이 멈춘다). Review focus에는 이 네 줄만 둔다 -->

## Scope

- Not in this PR: <!-- 일부러 뺀 것, 다음 층이나 Deferred로 넘긴 것 -->
- Out of scope changes: none <!-- 계획(plan의 Touches) 밖을 고쳤으면 이유 -->
