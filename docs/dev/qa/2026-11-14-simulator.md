# QA12: AI 처리 동의 머지 뒤 동의 화면 시뮬레이터 (2026-11-14)

- Build: `main` `39f09a7`(#353~#357 머지 뒤), iPhone 17 시뮬레이터, Debug. 로컬 서버를 같은 커밋으로 8081에 켬(V13 적용), 개발용 로그인
- Data: 로컬 DB의 개발용 계정. AI 처리 버전이 없는 기존 동의라 동의 화면이 다시 나옴
- Scope: S01 동의 화면(`v2-Agreement`). 줄 누르기, 모두 동의, 보기, 시작하기, 서버 기록(`ai_processing_version`). 라이트, 다크, 대비 증가, 가장 큰 글자(접근성 XXXL)
- Not covered: VoiceOver 읽기(시뮬레이터에서 소리 내어 읽기를 볼 수 없음, 실제 기기에서 볼 것), 보기로 연 문서(처리방침 페이지가 아직 없음, SEO-76)

## Findings

| ID | Screen | Severity | Status | PR |
| --- | --- | --- | --- | --- |
| QA12-01 | S01 동의, 가장 큰 글자 | P2 | fixed | 이 PR |
| QA12-02 | S01 동의, 체크 색 | P3 | fixed | 이 PR |
| QA12-03 | S01 동의, 필수 열 | P3 | fixed | 이 PR |

- 정상으로 본 것: 줄을 누르면 그 줄만 바뀜, 모두 동의가 네 줄을 함께 켜고 끔, 네 줄이 다 켜져야 시작하기가 눌림, 보기를 눌러도 체크가 그대로, 시작하기 뒤 서재로 가고 `user_agreements.ai_processing_version`이 `2026-11-13`, 다크와 대비 증가, 시작하기가 스크롤 밖 아래에 고정.

- 같이 바꾼 것: AI 처리 줄 설명을 사람이 정한 문구 "사진에서 뽑은 문장을 외부 AI 서비스로 보내 추천 문장, 연관 문장, 해보기를 만들어요"로 바꿈(2026-11-14). 업체 이름은 "보기"로 여는 개인정보 처리방침(SEO-76)에 적는다. `2026-11-13-user-ai-consent` intent의 Outcome("업체 이름이 보인다")과 AUTH-05 완료 기준, spec V17 문구와 어긋난다. 머지된 폴더라 고치지 않았다. `AgreementFourChecksSourceTests`의 문구 한 줄을 새 문구로 바꿈.
- 서버 `ai-processing-version`(`2026-11-13`)은 올리지 않음. 옛 문구로 동의한 실제 사용자가 없다(TestFlight 전).

## QA12-01 가장 큰 글자에서 줄 제목과 "필수"가 한두 글자씩 꺾임

- AS-IS: 체크 줄 제목, "필수", "보기"가 한 줄에 가로로 서서 제목이 "이용/약관/에/동의"로 꺾이고 "필수"가 "필/수"로 세로로 쪼개진다. AI 줄은 "필수"와 "보기"가 붙는다.
- TO-BE: 접근성 글자 크기에서는 "필수"가 제목 아래, "보기"가 그 아래로 내려간다. "보기"는 글자 줄에 맞춰 들여 쓰고 여전히 따로 누르는 버튼이다.
- Cause: HIG Typography: 큰 글자에서는 가로로 늘어선 것을 세로로 쌓는다. 서재 QA3-02와 같은 원인이다.
- Fix: `Agreement/AgreementView.swift` `rowLayout`, `titleRow`가 `dynamicTypeSize.isAccessibilitySize`일 때 `VStackLayout`으로 바꾼다.
- Verify: 시뮬레이터 접근성 XXXL에서 확인. `QA12SourceTests` "AUTH-04 QA12-01 …".

| AS-IS | TO-BE |
| --- | --- |
| ![](img/2026-11-14/QA12-01-before.png) | ![](img/2026-11-14/QA12-01-after.png) |

## QA12-02 동의 화면 체크만 검정

- AS-IS: 켜진 체크가 검정(`action`)이다. 해보기, 되짚어 보기, 문장 상세의 체크는 brand 초록이다.
- TO-BE: `DSCheckMark`를 써서 켜진 체크가 brand 초록이다.
- Cause: 동의 화면이 체크를 직접 그렸다. `design-system.md` 색 표(`action`: 선택된 체크)와 컴포넌트 절(`DSCheckMark`, brand)이 어긋나 있었다. 색 표와 `tokens.json`을 컴포넌트 절에 맞췄다.
- Fix: `Agreement/AgreementView.swift` `checkRow`, `docs/design/design-system.md`, `docs/design/tokens.json`(`action`, `on-action` 설명).
- Verify: `QA12SourceTests` "AUTH-04 QA12-02 …".

## QA12-03 "필수"가 줄마다 다른 열에 섬

- AS-IS: 보기가 없는 첫 줄(만 14세)만 "필수"가 맨 오른쪽에 있어 아래 세 줄의 "필수"와 열이 맞지 않는다.
- TO-BE: 첫 줄에도 보기 자리(44pt)를 비워 네 줄의 "필수"가 같은 열에 선다. 빈 자리는 VoiceOver가 읽지 않는다.
- Fix: `Agreement/AgreementView.swift` `viewSlotPlaceholder`.
- Verify: `QA12SourceTests` "AUTH-04 QA12-03 …".

| AS-IS | TO-BE |
| --- | --- |
| ![](img/2026-11-14/QA12-02-before.png) | ![](img/2026-11-14/QA12-02-after.png) |
