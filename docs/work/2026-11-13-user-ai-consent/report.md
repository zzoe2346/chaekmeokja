# Report: 가입 동의 화면에 AI 처리 동의 더하기

plan: [plan.md](plan.md) · Stack: #354~#357 (stack #358, 먼저 머지 #353)

Stopped: none
<!-- 스킬이 멈추면 `<스킬>: <이유>`로 바꾼다(예: `ship: PR #82 검사 2`). /queue가 이 줄을 보고 다시 꺼내지 않는다. 이어 가면 none으로 -->
Reviewed: 2026-11-17
<!-- 몰아 보기에서 사람이 보면 날짜로 바꾼다(docs/work/README.md "몰아 보기") -->

## Read first
<!-- 사람이 뒤집을 만한 것만, 다섯 줄까지(실패한 채 올린 것, spec과 부딪힌 것은 이 수에 넣지 않는다): spec Decisions의 (위험: …, 묻지 않음)·(코드 모양)·(바꾸기) 결정(/slice가 세 줄까지 옮긴다), 앱이 보는 동작이 spec과 달라진 것, kept한 위험 중 큰 것, 실패한 채 올린 것, spec·마이그레이션을 바꿔야 할 것 같은 것, 폴더를 나눴어야 했던 것 -->
- design: AI 처리 동의 기록은 새 테이블이 아니라 `user_agreements`의 칸 하나(`ai_processing_version`, 비울 수 있음) (spec Decisions)
- design: `POST /me/agreements`의 `aiProcessingVersion`은 필수, 없으면 422. TestFlight 옛 빌드는 새 빌드를 깔아야 풀린다 (spec Decisions)
- 1: `/app-config`의 `agreements.aiProcessingVersion`은 OpenAPI에서 필수가 아니다(값은 늘 있음). 머지된 IOS-12 V4가 생성 클라이언트로 옛 본문을 읽어서다(Changes)
- 3: AI 처리 "보기"가 처리방침을 여는 연결과, 줄마다 맞는 체크를 바꾸는 연결은 테스트가 보지 않는다(V16은 모델 메서드, V17은 문자열 셈). 리뷰 Medium 둘을 kept

## Assumptions
<!-- spec에 답이 없어 정한 것. 위험에 걸리면 끝에 (위험: <이름>) -->
- slice: spec의 "고칠 머지된 테스트" 중 `AgreementTests` V12·V13은 먼저 낼 폴더 없는 PR로 못 고친다. 새 칸(`termsAgreed` 등)이 main에 없어 컴파일되지 않는다. 단위 3의 테스트 커밋에서 준비 줄(나머지 세 체크 켜기)만 더하고 판정 줄은 그대로 둔다
- slice: 서버 세 테스트는 본문에 맞는 `aiProcessingVersion`을 더하는 폴더 없는 PR로 먼저 고친다. main 서버는 모르는 칸을 무시해 그대로 통과한다
- build: 먼저 머지할 폴더 없는 PR #353(`fix/agreement-ai-version-tests`)을 열었다. 서버 세 테스트 본문에 `aiProcessingVersion`, iOS 소스 검사 셋은 옛·새 화면을 둘 다 받게 함. 사람이 "머지해"로 머지한 뒤 `/build` 이어 가기
- 3: 체크 줄의 선택됨은 `.accessibilityAddTraits(.isSelected)` 뒤 `.accessibilityRemoveTraits(isOn ? [] : .isSelected)`로 꺼질 때 뺀다. V17이 `.accessibilityAddTraits(.isSelected)` 문자열을 세기 때문이고, 뷰 정체성을 바꾸지 않는다
- 3: 체크 원 켜짐 색은 `DSColor.action`, 꺼짐은 `DSColor.controlOff`, "보기"는 `DSColor.brand`(시안 #000, 링크 #2f6b4f를 DS 토큰으로)
- 3: 카드 영역을 `ScrollView`에 넣고 오류 문구와 시작하기는 아래에 고정했다(spec "넘치면 카드 영역이 스크롤된다")
- slice: 소스 검사 세 테스트(`PeriodSourceTests` V20, `QA10SourceTests` QA10-08, `RadiusColorRowSourceTests` V15)는 옛·새 동의 화면을 둘 다 받게 고친다. 정확한 새 문구는 V17이 본다(#317과 같은 방식)

## Changes
<!-- plan과 달라진 것. Touches 밖을 고친 것 포함 -->
- 1: `/app-config`의 `agreements.aiProcessingVersion`을 OpenAPI에서 필수로 두지 않았다(`@Nullable` + `NON_NULL`, 값은 늘 있음). 머지된 `AuthHeaderTests` IOS-12 V4가 생성 클라이언트(`client.appConfigGet()`)로 이 칸 없는 옛 본문을 읽어, 필수면 디코딩에 실패한다. spec Decisions "필수 여부가 앱 컴파일을 깨지 않는다"는 이 테스트를 놓쳤다. `Policies.blurWarnBelow`와 같은 방식

## Risk decisions
<!-- 리뷰 지적과 Verify 밖 위험. 고친 것까지 전부 -->

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 1: 옛 앱이 세 칸만 보내면 첫 가입 확인이 늘 422(계약) | Medium | kept | spec "이미 나간 앱": App Store 출시 전, TestFlight 옛 빌드는 새 빌드로 풀린다. 출시 뒤 바꾸면 `minSupportedVersion`을 함께 올린다 | 1 |
| 1: V13 nullable 칼럼 추가(스키마변경) | Low | kept | 더하기만, 옛 코드는 NULL로 넣어 배포 중에도 깨지지 않음. V5가 옛 행을 본다 | 1 |
| 1: `@NotBlank` 새 필수 설정이 빠지면 기동 실패 | Low | kept | 의도한 동작, 기본값은 `application.yml`. V1이 본다 | 1 |
| 1: 422 문구·응답에 버전 문자열만 | Low | kept | 데이터노출 없음 | 1 |
| 1: 같은 확인 두 번이면 행 두 개 | Low | kept | AUTH-04 때부터의 동작, 사용자 행 잠금으로 순서 지킴 | 1 |
| 1: 권한, 새 경로 없음 | Low | kept | principal에서 사용자를 읽음. V7 | 1 |
| 1: V3이 키 없는 본문을 직접 보내지 않음 | Low | kept | V2 대조군(세 칸만)이 같은 경우를 본다 | 1 |
| 2: 옛 JSON(키 없음)과 옛 저장 기록 읽기(계약) | Low | kept | `String?` 합성 Codable이 nil로 읽는다. V12 대조군, V15 | 2 |
| 2: `/app-config`에 값이 빠지면 nil을 보내 422로 동의 화면에 머묾 | Low | kept | 서버가 늘 값을 준다(V1, 빈 값이면 기동 실패) | 2 |
| 2: `Agreements.init`의 AI 기본값 nil이라 빠뜨려도 컴파일됨 | Low | kept | spec·plan이 정한 기본값, 지금 호출부 호환 | 2 |
| 2: 복사한 `openapi.yaml`이 서버 생성물과 같은지 | Low | kept | `docs/common/openapi.yaml`을 그대로 복사했다(`OpenAPIDocumentTests`) | 2 |
| 3: AI 처리 "보기" 버튼이 `openPrivacy`에 이어졌는지 테스트가 안 봄 | Medium | kept | 코드는 맞다(`viewButton(action: model.openPrivacy)`). Verify 밖 시나리오라 테스트를 지어 넣지 않음 | 3 |
| 3: 뷰의 각 줄이 맞는 속성을 토글하는지, 모두 동의 줄 연결 | Medium | kept | spec V17이 문자열 셈으로 정한 한계. 코드는 줄마다 자기 칸을 `toggle()` | 3 |
| 3: 꺼진 줄의 `.isSelected` 빼기(`accessibilityRemoveTraits`)가 빠져도 V17 통과 | Low | kept | 지금 코드에 있다. VoiceOver는 화면 확인 몫 | 3 |
| 3: 큰 글자에서 잘림, 겹침 | Low | kept | `ScrollView`와 `fixedSize`로 대비, 화면 확인 몫(App-only) | 3 |
| 3: 422 뒤 재전송, 중복 누름 | Low | kept | `canStart`가 `isSubmitting` 포함. V14 | 3 |
<!-- Severity: 리뷰 등급 High·Medium·Low. High를 kept로 두면 /ship이 멈춘다 -->

## Not tested
<!-- 테스트가 확인하지 않는 것(틀려도 통과할 것). 리뷰 ①에서 -->
- slice: V6(나이 검사)와 V7(인증)은 spec에 `(지금도 맞음)`. 구현 전에도 통과한다
- 1: V6, V7은 구현 전에도 통과(spec `(지금도 맞음: 나이 검사는 그대로)`, `(지금도 맞음: 인증 설정 그대로)`)
- 1: 약관·처리방침 버전과 AI 버전이 함께 틀린 경우의 `details.fields` 조합
- 1: 같은 확인을 동시에 두 번 보낸 경쟁(기존 사용자 행 잠금)
- 2: 약관이나 처리방침만 다르고 AI 버전은 같은 경우의 분기(이 층에서 바뀐 동작 아님)
- 2: `AppModel.confirmAgreements` 뒤 `saveConfirmedAgreements`가 AI 버전까지 저장하는지(V15는 저장소에 직접 넣은 기록으로 본다)
- 2: `/app-config`의 AI 버전이 nil(옛 서버)이고 `GET /me`도 nil일 때 `.main`이 되는 경우
- 3: 줄 높이 52 이상, "보기" 44×44 이상, 라이트·다크·대비 증가·가장 큰 글자에서 잘림이나 겹침, VoiceOver 읽기(spec "화면 확인", plan App-only)
- 3: "보기"를 눌러도 체크가 안 바뀌는 것은 뷰의 버튼 분리로만 보장(V16은 모델 메서드를 부른다)
- 3: 시작하기와 오류 문구가 스크롤 밖에 고정되는지
