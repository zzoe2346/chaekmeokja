# Spec: 촬영 확인 카드 (찍은 사진을 보고 저장할지 고르기)

intent: [intent.md](intent.md) · previous: 2026-11-09-ios-reading-session
depends: none
roadmap: none
linear: SEO-56
screens: v2-Capture, v2-CaptureOriginal, v2-CaptureBlur (캔버스 버전 1794474292-cd87)

## Design

S06의 흐리지 않은 사진 흐름만 바꾼다. 흐림 카드, 한도, 권한, 전처리, 업로드 큐, 기기 OCR은 [`2026-11-09-ios-reading-session`](../2026-11-09-ios-reading-session/spec.md)·[`2026-11-11-worker-device-ocr`](../2026-11-11-worker-device-ocr/spec.md) 그대로다. 기준 동작은 `proto/capture-confirm`(커밋 `6552978`)의 Capture 파일이다. 그 커밋의 `ReadingModel.swift`는 PR #289 몫이라 가져오지 않는다.

### S06 확인 카드 (CAP-01·02, `v2-Capture`)

- 셔터 → 전처리 → 흐림 점수가 `blurWarnBelow` 이상이면 확인 카드. 미만이면 지금의 흐림 카드.
- 확인 카드가 뜨면:
  - 미리 보기 자리를 찍은 사진이 덮는다(검은 바탕, 둥근 모서리, 오른쪽 아래 "크게 보기"). 사진을 누르면 원본 보기(CAP-09).
  - 아래 셔터 띠 자리가 카드가 된다. 제목 "잘 찍혔어요", 둘째 줄은 보통 모드 "N번째 사진이에요"(N = S05 사진 수 + 1), 다시 찍기 모드 "이 쪽을 이 사진으로 바꿔요".
  - 버튼: "완료"(주 버튼, 가로 전체), 그 아래 "다시 찍기"와 "다음 쪽"을 반씩. 다시 찍기 모드는 "다음 쪽"이 없고 "다시 찍기"가 가로 전체.
  - 시간이 지나도 저장하지 않는다. 진행 막대와 시간 재기(`tick`)는 없앤다.
  - 셔터는 막힌다. 확인 카드나 흐림 카드가 떠 있으면 셔터를 눌러도 아무 일이 없다. "카드가 떠 있을 때 셔터를 다시 누르면 앞 사진을 확정한다"는 동작을 없앤다.
- 버튼:
  - "완료": 저장(큐에 넣기) → S05. 다시 찍기 모드면 S08의 같은 자리.
  - "다음 쪽": 저장 → 카드를 지우고 카메라에 남는다. 셔터가 다시 켜진다.
  - "다시 찍기": 사진을 버리고 카드를 지운다. 큐, 파일, 서버에 흔적이 없다(CAP-02).
- 저장에 실패하면(디스크 쓰기 실패) 카드와 "사진을 저장하지 못했어요"를 남기고 화면을 옮기지 않는다. 지금 동작 그대로다.

### 원본 보기 (CAP-09, `v2-CaptureOriginal`)

- 확인 카드의 사진을 누르면 전체 화면으로 연다. 검은 바탕, 찍은 JPEG(`cardImage`) 전체.
- 두 손가락 확대(1배 아래로는 줄지 않음), 두 번 누르면 1배. 위 왼쪽 닫기(원본 닫기)는 확인 카드로 돌아간다.
- 아래에 확인 카드와 같은 버튼을 사진 위 모양(흰 주 버튼, 유리 보조 버튼)으로 둔다. 누르면 원본 보기를 닫고 확인 카드의 그 버튼과 같은 일을 한다.
- 카드가 사라지면(저장, 버리기) 원본 보기도 닫힌다. 저장이 실패해 카드가 남으면 원본 보기도 열린 채 남고 "사진을 저장하지 못했어요"를 보인다.
- 열림 상태는 `CaptureModel`이 가진다(`showsOriginal`, `openOriginal()`, `closeOriginal()`). 테스트가 모델로 본다.

### 위 닫기 (CAP-10, CAP-01)

- `CaptureModel.savedHere`: 이 카메라 화면(모델 하나)에서 저장한 장수. 화면을 새로 열면 0.
- `savedHere`가 0이면 위 왼쪽은 지금의 X(닫기). 1 이상이면 "완료" 글자 버튼(유리, 강조).
- 둘 다 같은 일을 한다: 확인 카드가 떠 있으면 그 사진을 저장하고 S05로. 흐림 카드가 떠 있으면 버리고 S05로(지금 그대로). 카드가 없으면 그냥 S05로.

### 정책 값 정리 (P-CAP-01)

- P-CAP-01(`thumbnailSeconds`)을 (결번)으로 둔다. 다시 쓰지 않는다.
- 지울 곳: 서버 `PolicyProperties.thumbnailSeconds`, `application.yml` `thumbnail-seconds`, `AppConfigResponse.Policies.thumbnailSeconds`, `docs/common/openapi.yaml`(properties와 required)과 iOS 사본 `ios/Packages/APIClient/Sources/APIClient/openapi.yaml`, `docs/common/conventions.md` "앱 설정" 예시, iOS `AppConfig.thumbnailSeconds`(저장 프로퍼티, init 인자, 디코딩).
- 이미 나간 앱: 스토어에 나간 앱은 없다. 기기에 깔린 시험 빌드는 이 칸을 optional로 읽는다. 칸이 없으면 썸네일 카드가 뜨자마자 확정된다(`2026-11-09-ios-reading-session` report Assumptions 8). 깨지지 않고 옛 동작이 빨라질 뿐이라 받아들인다.

### 문서

- `docs/common/screens.md`: S06 흐름(`S06 -->|찍고 잠시 뒤 자동| S05`를 "완료"로), S06→S05 설명 줄, S06 화면 표 줄, 시안 표의 `v2-Capture` 상태 이름("찍은 직후 확인 카드")과 새 줄 `v2-CaptureOriginal`(동작 기준 이 폴더 CAP-09).
- `docs/design/design-system.md`: 촬영 화면 문구나 버튼 규칙이 적혀 있으면 이 폴더 문구로 맞춘다.

## Decisions

<!-- 읽음: docs/work/2026-11-09-ios-reading-session/spec.md·report.md (지금 S06 동작, V20~V25·V72), docs/work/2026-11-05-photo-capture/spec.md (P-CAP-01 기준), docs/common/screens.md (S06 줄, 시안 표), docs/common/conventions.md·openapi.yaml (app-config 계약), server PolicyProperties·AppConfigResponse·application.yml (값 쓰는 곳), proto/capture-confirm 6552978 (기준 동작), 캔버스 SheetBar·Viewer·v2-Capture (시안), docs/dev/risk.md (위험 표) -->
- 기준 동작은 시험 빌드 B안이다. 사용자가 실기기에서 보고 정했다 (intent)
- `thumbnailSeconds`를 서버, 계약, 문서, 앱에서 모두 지운다. 응답에만 남기고 앱만 읽지 않는 안은 버렸다. 쓰지 않는 정책 값이 계약에 남지 않게 한다. 스토어에 나간 앱이 없고 앱은 이 칸을 optional로 읽는다 (위험: 계약)
- 확인 카드가 떠 있을 때 위 닫기는 사진을 저장하고 닫는다. 버리는 안은 버렸다. 사용자가 사진을 말없이 잃지 않는다. 버리려면 "다시 찍기"가 있다 (위험: 작업유실)
- 확인 카드의 사진은 고를 때까지 메모리에만 둔다. 백그라운드로 가도 카드는 그대로 남고, 앱이 종료되면 그 한 장은 사라진다. 백그라운드에서 저장하는 안은 버렸다. 고르지 않은 사진은 저장하지 않는다는 규칙을 한결같게 하고, 잃는 것은 아직 고르지 않은 한 장뿐이다 (위험: 작업유실)
- "완료"·"다음 쪽"·위 닫기를 빠르게 두 번 눌러도 한 장만 저장한다. 저장 시작에서 카드와 대기 사진을 먼저 지우고(지금 `confirmPending`), 버튼 함수는 카드가 확인 카드일 때만 움직인다 (위험: 중복, 묻지 않음)
- 셔터는 카드가 하나라도 떠 있으면 막는다(`isShutterEnabled = card == nil && …`). 흐림 카드만 막던 것을 넓힌다. 카드와 다음 사진이 섞이지 않는다 (시험 빌드)
- 다시 찍기 모드에서 "다음 쪽"은 보이지 않는다. 모델의 `saveAndNext()`를 다시 찍기 모드에서 부르면 저장하고 닫는다(한 장만 찍는 모드라서). 시험 빌드 그대로 (REV-08)
- `savedHere`는 모델 인스턴스의 수로 센다. S05의 사진 수(서버·큐)와 따로 둔다. "이 화면에서 찍었나"만 알면 되고 PR #289의 사진 수 고침과 엮이지 않는다
- "다음 쪽"으로 카메라에 남아도 한도는 셔터마다 S05 사진 수로 본다(지금 `shutter`의 한도 검사 그대로). 확정 뒤 `onConfirmed`가 S05 사진 수를 갱신하므로 이어 찍기에서도 막힌다 (위험: 자원소모, 묻지 않음)
- 원본 보기에서 저장이 실패하면 원본 보기를 닫지 않는다. 시험 빌드는 누르자마자 닫았지만, 실패 문구를 보는 곳이 사라지지 않게 한다
- 원본 보기 열림 상태를 뷰 `@State`가 아니라 모델에 둔다. 시험 빌드는 뷰에 두었지만, 모델에 두어야 CAP-09를 테스트로 본다
- 확인 카드 둘째 줄의 N은 `photoCount() + 1`(S05가 넘기는 사진 수)이다. 사진 수가 틀리는 문제는 PR #289가 고친다
- 확인 카드 버튼 모양은 시험 빌드의 `ConfirmButtonStyle`(카드 위 검정·회색 캡슐, 사진 위 흰 캡슐·유리)을 쓴다. DesignSystem 패키지에 새 컴포넌트를 더하지 않는다. 쓰는 곳이 S06 한 곳뿐이다
- `CaptureCard.thumbnail` 이름은 그대로 둔다. 이름을 바꾸면 머지된 테스트 여럿(`card == .thumbnail`)을 고쳐야 하는데 얻는 것이 없다. 주석만 "확인 카드"로 바꾼다
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/CaptureFlowTests.swift` "CAP-01 V20 셔터, 흐림 점수 0.8, blurWarnBelow 0.3, thumbnailSeconds 2.5 → 썸네일 카드. 2.4초 → 큐 0장 / 2.5초 → 큐 1장(captured), S05로 돌아감" (새 동작: V1·V2)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/CaptureFlowTests.swift` "CAP-02 V21 썸네일 카드에서 다시 찍기 → … 대조군: 카드가 떠 있을 때 셔터 → 앞 사진 큐에 1장, 새 썸네일 카드" (새 동작: V4·V5)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/CaptureFlowTests.swift` "CAP-03 V22 흐림 점수 0.29 → 흐림 카드, 셔터 꺼짐 / 0.3 → 썸네일 카드 …"의 경계 줄 `edge.model.isShutterEnabled` 참 (새 동작: V1, 확인 카드에서 셔터 막힘)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/CaptureFlowTests.swift` "P-CAP-01 V72 thumbnailSeconds를 4로 받음 → 3.9초 큐 0장 / 4.0초 큐 1장" (지움, 새 동작: V2·V13)
- 고칠 머지된 테스트: `ios/ChaekmeokjaTests/CapturePhotoLibraryTests.swift` "P-CAP-05 V28 촬영 확정 → 사진 보관함 접근 API 호출 0번 …"이 `tick()`과 시계 2.5초로 확정한다 (새 동작: "다음 쪽"으로 확정, V3)
- 고칠 머지된 테스트(준비): `CaptureFakes.swift` `CaptureFixtures.config(thumbnailSeconds:)`, `UploadClientOcrFakes.swift`·`UploadClientOcrRejectTests.swift`의 `AppConfig(thumbnailSeconds: 2.5, …)`. `AppConfig` init에서 인자가 빠지면 컴파일되지 않는다 (새 동작: V13)
- Dependencies: none

## Verify

- 확인 카드 (CAP-01·02). 모두 `CaptureHarness`(가짜 카메라·처리기·큐·시계)로 본다.
  - V1 (CAP-01) 셔터, 흐림 점수 0.8, `blurWarnBelow` 0.3 → `card == .thumbnail`, `cardImage`가 처리한 JPEG, `isShutterEnabled` 거짓. 이때 셔터를 한 번 더 → 처리기 호출 1번 그대로, 큐 0장, `cardBlurScore` 0.8 그대로. 대조군: 카드 전(onAppear 뒤) → `isShutterEnabled` 참. 경계: 점수 0.3 → 확인 카드, 셔터 거짓
  - V2 (CAP-01) 확인 카드에서 시계를 10초, 600초로 옮김 → 큐 0장, `card == .thumbnail`, 닫기 0번. 그 뒤 "완료" → 큐 1장(`captured`, `blurScore` 0.8), 닫기 1번, `onConfirmed` 1번
  - V3 (CAP-01) 확인 카드에서 "다음 쪽" → 큐 1장, 닫기 0번, `card` nil, `isShutterEnabled` 참, `savedHere` 1. 다시 셔터와 "다음 쪽" → 큐 2장, `shotOrder`가 서로 다름, 닫기 0번. 대조군: "완료" → 닫기 1번
  - V4 (CAP-02) 확인 카드에서 "다시 찍기" → 큐 0장, 큐 폴더에 사진 파일 없음, 업로드 깨우기 0번, 닫기 0번, `card` nil, `isShutterEnabled` 참, `savedHere` 0
  - V5 (CAP-02) "다시 찍기" 뒤 셔터, "다음 쪽" → 큐 1장, 그 `blurScore`가 두 번째 사진의 점수(첫 사진 0.8, 둘째 0.9면 0.9)
  - V6 (CAP-01) 확인 카드에서 "완료"를 기다리지 않고 두 번 부름(`async let` 둘) → 큐 1장, 닫기 1번. "다음 쪽" 두 번 → 큐 1장. 대조군: 두 번째 셔터 뒤 "다음 쪽" → 큐 2장 (위험: 중복)
  - V7 (CAP-01) 큐 쓰기가 실패하는 가짜 큐에서 "완료" → 큐 0장, `card == .thumbnail`, `cardImage` 그대로, `message` "사진을 저장하지 못했어요", 닫기 0번, `savedHere` 0. 대조군: 다음에 쓰기가 성공하면 "완료" → 큐 1장, 닫기 1번
  - V8 (CAP-01) 흐림 점수 0.29(기준 0.3) → 흐림 카드, 확인 카드 버튼 함수("완료"·"다음 쪽")를 불러도 큐 0장, `card == .blur`. "그대로 쓰기" → 큐 1장, 닫기 1번 (흐림 카드 그대로)
- 원본 보기 (CAP-09)
  - V9 (CAP-09) 확인 카드에서 `openOriginal()` → `showsOriginal` 참. `closeOriginal()` → 거짓, `card == .thumbnail`, 큐 0장. 대조군: 카드 없을 때 `openOriginal()` → 거짓 그대로
  - V10 (CAP-09) 원본 보기에서 "다음 쪽" → 큐 1장, `showsOriginal` 거짓, `card` nil, 닫기 0번 / "다시 찍기" → 큐 0장, `showsOriginal` 거짓, `card` nil / "완료" → 큐 1장, `showsOriginal` 거짓, 닫기 1번
- 위 닫기 (CAP-10, CAP-01)
  - V11 (CAP-10) 화면을 열면 `savedHere` 0(위 X). "다음 쪽" 한 번 → 1("완료" 글자). "다시 찍기"만 한 번 → 0 그대로. 같은 세션으로 모델을 새로 만들면 0
  - V12 (CAP-01) 확인 카드가 떠 있을 때 위 닫기(`close()`) → 큐 1장, 닫기 1번. 대조군: 흐림 카드가 떠 있을 때 → 큐 0장, 닫기 1번 / 카드 없음 → 큐 0장, 닫기 1번 / 저장 실패 가짜 큐 → 닫기 0번, 카드 남음
- 다시 찍기 모드 (REV-08)
  - V14 (REV-08) 다시 찍기 모드(`replacesPhotoId` "p-1", `shotOrder` 3)에서 셔터 → 확인 카드, 둘째 줄 "이 쪽을 이 사진으로 바꿔요", "다음 쪽" 보이지 않음(모델 값 `showsNextPage` 거짓). "완료" → 큐 1장(`replacesPhotoId` "p-1", `shotOrder` 3), 닫기 1번. 대조군: 보통 모드, S05 사진 수 3 → 둘째 줄 "4번째 사진이에요", `showsNextPage` 참
  - V16 (REV-08) 다시 찍기 모드 확인 카드에서 `saveAndNext()` → 큐 1장(`replacesPhotoId` "p-1", `shotOrder` 3), 닫기 1번. 대조군: 보통 모드 `saveAndNext()` → 닫기 0번
  - V17 (REV-08·CAP-02) 다시 찍기 모드 확인 카드에서 "다시 찍기" → 큐 0장, 닫기 0번, `card` nil, `isShutterEnabled` 참
- 이어 찍기와 한도 (CAP-01, P-CAP-04)
  - V18 (P-CAP-04) `maxPhotosPerSession` 3, S05 사진 수 2(확정마다 `onConfirmed`가 사진 수를 1 늘리는 가짜) → 셔터, "다음 쪽" → 큐 1장. 다시 셔터 → `showsPhotoLimit` 참, `card` nil, 처리기 호출 1번 그대로, 큐 1장 그대로. 대조군: 한도 4 → 같은 순서에서 `card == .thumbnail`, 둘째 줄 "4번째 사진이에요" (위험: 자원소모)
- 막힌 셔터와 중복 (CAP-01)
  - V19 (CAP-01) 흐림 카드(점수 0.29)에서 셔터를 한 번 더 → 처리기 호출 1번 그대로, `cardBlurScore` 0.29 그대로, 큐 0장
  - V20 (CAP-01) 확인 카드에서 `async let`으로 `close()` 둘 → 큐 1장, 닫기 1번. "완료"와 `close()`를 함께 → 큐 1장. 대조군: 셔터, "다음 쪽", 셔터, `close()` → 큐 2장 (위험: 중복)
- 원본 보기에서 저장 실패 (CAP-09)
  - V21 (CAP-09) 원본 보기가 열린 채 쓰기 실패 큐로 "완료" → `showsOriginal` 참 그대로, `card == .thumbnail`, `message` "사진을 저장하지 못했어요", 닫기 0번. 대조군: 다음에 쓰기가 성공하면 "완료" → `showsOriginal` 거짓, 큐 1장, 닫기 1번
- 정책 값 (P-CAP-01)
  - V13 (P-CAP-01) 서버 `GET /app-config` → `policies`에 `thumbnailSeconds` 칸이 없음. 대조군: `blurWarnBelow`, `maxPhotosPerSession`은 있음. `docs/common/openapi.yaml`에 `thumbnailSeconds`가 없고 iOS 사본과 바이트가 같음(기존 openapi 검사). `AppConfig` 디코딩: `thumbnailSeconds: 1.5`가 들어 있는 옛 응답 JSON → 디코딩 성공, 다른 칸 값 그대로
- 개인정보
  - V15 (CAP-01) V2·V3·V7 뒤, 그리고 원본 보기가 열린 상태(V9)에서 `CaptureModel`과 큐의 로그·`String(describing:)` → JPEG 바이트, 파일 경로의 세션 ID 밖 값, 기기 OCR 글을 포함하지 않음. 대조군: V7 뒤 로그에 "저장하지 못" 실패 종류는 있음

## Deferred

- 확인 카드가 떠 있는 동안 세션이 서버에서 자동 종료되는 경우: 저장하면 지금 큐의 `SESSION_CLOSED` 처리(`2026-11-09-ios-reading-session`)를 그대로 탄다. 새로 정할 것이 없어 Verify에 넣지 않았다.
- 뷰 모양(사진이 미리 보기를 덮음, 카드 색, 버튼 배치, 확대 제스처)은 테스트하지 않는다. `/ship` 전 실기기 QA로 본다(시험 빌드와 같은지).
- 백그라운드 저장(위험 결정에서 버린 B안): 사진을 잃었다는 QA·사용자 보고가 생기면 다시 본다.
