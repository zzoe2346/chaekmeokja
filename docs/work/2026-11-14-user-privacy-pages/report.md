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

- 2: 처리방침은 "사진은 AI로 보내지 않음"인데 `WORKER_ANALYZER`로 LlmPick을 켜면 경고 없이 사진이 나간다. 규칙(`worker/CLAUDE.md`)뿐이고 코드로는 막지 않음. 막으려면 워커 시작 때 거부하는 PR

## Assumptions
<!-- spec에 답이 없어 정한 것. 위험에 걸리면 끝에 (위험: <이름>) -->
- slice: V16 고치기를 "먼저 머지" PR로 두지 않음. 새 이름이 부를 `openAIProcessing()`이 main에 없어 먼저 낼 PR이 컴파일되지 않고, 지금 판정(`openPrivacy()` → `PrivacyURL`)은 새 동작에서도 맞다. 새 동작은 V1이 본다
- slice: V2의 두 경우를 Info.plist 대신 `AppLinks.url(_:fragment:)`(조각이 이미 있는 주소)와 `AppLinks.privacyAIURL(in:)`(키 없는 번들, 테스트 번들)로 확인한다. 앱 번들 값을 테스트에서 바꿀 수 없어서
- slice: 문서 갱신(`work/README.md` LEGAL 영역, `README.md` 지도, `screens.md` 시안 표)은 단위 2의 구현 커밋에 넣는다. V4~V8이 모두 지금도 맞아 구현 커밋에 코드가 없기 때문

## Changes
<!-- plan과 달라진 것. Touches 밖을 고친 것 포함 -->
- 2: Touches 밖 `worker/src/…/analysis/analyzers.py`(모듈 설명만)와 `worker/CLAUDE.md` 규칙 한 줄을 고침. 리뷰 ② High(LlmPick 사진 전송) 때문
- 2: `docs/legal/privacy.md` Apple 표 "보내는 것"에 복습 번호를 더함(리뷰 ② Low)

## Risk decisions
<!-- 리뷰 지적과 Verify 밖 위험. 고친 것까지 전부 -->

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 1: V2 키 없는 번들을 모델이 아닌 `AppLinks.privacyAIURL(in:)`로만 확인 | Low | kept | 모델은 한 줄 위임, 앱 번들 값을 테스트에서 바꿀 수 없음(slice Assumptions) | 1 |
| 1: `url(_:fragment:)` URLComponents 실패 시 조각 없이 base | Low | kept | 처리방침 첫머리가 열릴 뿐, 오류 아님 | 1 |
| 1: 사이트 앵커 공개 전에 앱이 나가면 `#ai`가 먹지 않음 | Low | kept | 배포 순서. 사이트 PR은 App Store 제출 전(spec 공개 조건) | 1 |
| 2: 처리방침 "사진 파일은 보내지 않음"인데 `LlmPickAnalyzer`는 사진을 Anthropic으로 보냄, 막는 규칙 없음(데이터노출) | High | fixed | `analyzers.py` 설명과 `worker/CLAUDE.md` 규칙: 운영 기본값으로 두지 않고, 켜려면 처리방침부터. 기본값은 V7이 지킴 | 2 |
| 2: APNs payload의 복습·문장 공개 ID가 Apple 표에 없음 | Low | fixed | 표 "보내는 것"에 "열 복습의 번호(사람을 알아볼 수 없는 값)" | 2 |
| 2: 고친 뒤에도 `WORKER_ANALYZER`로 LlmPick을 켜면 경고·거부 없이 사진이 나감(다시 본 리뷰) | Medium | kept | 다시 본 리뷰의 새 지적은 고치지 않음(/build 규칙). 운영 설정은 사람이 정하고 규칙은 `worker/CLAUDE.md`. 막으려면 워커 시작 때 LlmPick을 거부하는 폴더 없는 PR | 2 |
| 2: RuleFirst의 Vision 대체가 외부로 나가지 않는지 소스로 다시 확인 안 함 | Medium | kept | Apple Vision은 기기(macOS) 안 OS 기능(ADR 0032). 다시 본 리뷰의 새 지적 | 2 |
| 2: 업체 보유 기간·학습 정책은 코드 밖이라 바뀌면 어긋남, 확인 날짜가 자리 값 | Medium | kept | 사이트에 올리는 날 출처를 다시 열어 확인 날짜를 채운다(spec 사이트에 올리기) | 2 |
| 2: 시행일 검사가 꼴만 봄, 필수 문구는 문서 어디든 있으면 통과 | Low | kept | spec V5·V6이 정한 범위. 글을 다듬을 때 테스트를 고치지 않게 | 2 |
<!-- Severity: 리뷰 등급 High·Medium·Low. High를 kept로 두면 /ship이 멈춘다 -->

## Not tested
<!-- 테스트가 확인하지 않는 것(틀려도 통과할 것). 리뷰 ①에서 -->
- 1: V3은 소스 문자열 셈이라 같은 줄이 다른 버튼에 붙어도 통과한다. 화면에서 AI 줄 "보기"를 눌러 보는 것은 App-only
- 1: Info.plist `PrivacyURL`에 이미 조각이 있어도 V1은 갈아 끼워 통과한다
- 2: 처리방침의 "보내는 것"이 서버·워커의 실제 요청 본문과 같은지는 테스트가 보지 않는다(리뷰 ②가 읽어서 대조함). 보내는 필드를 바꾸면 `worker/CLAUDE.md` 규칙대로 같은 PR에서 고친다
- slice: V4~V8은 spec에 `(지금도 맞음)`. 페이지 초안이 docs 층에 있고 워커 기본값·Info.plist 주소는 이미 맞아 구현 전에도 통과한다
