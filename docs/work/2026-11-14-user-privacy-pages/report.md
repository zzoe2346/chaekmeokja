# Report: 개인정보 처리방침·이용약관·지원 페이지

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
<!-- 스킬이 멈추면 `<스킬>: <이유>`로 바꾼다(예: `ship: PR #82 검사 2`). /queue가 이 줄을 보고 다시 꺼내지 않는다. 이어 가면 none으로 -->
Reviewed: none
<!-- 몰아 보기에서 사람이 보면 날짜로 바꾼다(docs/work/README.md "몰아 보기") -->

## Read first
<!-- 사람이 뒤집을 만한 것만, 다섯 줄까지(실패한 채 올린 것, spec과 부딪힌 것은 이 수에 넣지 않는다) -->
- design: 처리방침은 "사진은 AI로 가지 않음". 워커 `LlmPickAnalyzer`는 사진을 보내므로 운영 기본값을 바꾸려면 처리방침부터 고친다 (spec Decisions)
- slice: spec의 "고칠 머지된 테스트"(AUTH-05 V16 이름·주석)는 스택 전에 고치지 않고 머지 뒤 폴더 없는 PR로 한다 (Assumptions)
- design: 페이지 초안의 기한(문의 3일, 권리 요구 10일, 종료 알림 30일, 약관 변경 7일)은 사람이 정하지 않았다. 사이트에 올리기 전에 볼 것

## Assumptions
<!-- spec에 답이 없어 정한 것. 위험에 걸리면 끝에 (위험: <이름>) -->
- slice: V16 고치기를 "먼저 머지" PR로 두지 않음. 새 이름이 부를 `openAIProcessing()`이 main에 없어 먼저 낼 PR이 컴파일되지 않고, 지금 판정(`openPrivacy()` → `PrivacyURL`)은 새 동작에서도 맞다. 새 동작은 V1이 본다
- slice: V2의 두 경우를 Info.plist 대신 `AppLinks.url(_:fragment:)`(조각이 이미 있는 주소)와 `AppLinks.privacyAIURL(in:)`(키 없는 번들, 테스트 번들)로 확인한다. 앱 번들 값을 테스트에서 바꿀 수 없어서
- slice: 문서 갱신(`work/README.md` LEGAL 영역, `README.md` 지도, `screens.md` 시안 표)은 단위 2의 구현 커밋에 넣는다. V4~V8이 모두 지금도 맞아 구현 커밋에 코드가 없기 때문

## Changes
<!-- plan과 달라진 것. Touches 밖을 고친 것 포함 -->

## Risk decisions
<!-- 리뷰 지적과 Verify 밖 위험. 고친 것까지 전부 -->

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
<!-- Severity: 리뷰 등급 High·Medium·Low. High를 kept로 두면 /ship이 멈춘다 -->

## Not tested
<!-- 테스트가 확인하지 않는 것(틀려도 통과할 것). 리뷰 ①에서 -->
- slice: V4~V8은 spec에 `(지금도 맞음)`. 페이지 초안이 docs 층에 있고 워커 기본값·Info.plist 주소는 이미 맞아 구현 전에도 통과한다
