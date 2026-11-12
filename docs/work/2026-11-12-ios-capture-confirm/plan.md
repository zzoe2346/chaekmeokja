# Plan: 촬영 확인 카드 (찍은 사진을 보고 저장할지 고르기)

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state
- `CaptureModel`은 흐리지 않은 사진을 `.thumbnail` 카드로 띄우고 `tick()`이 `thumbnailSeconds`가 지나면 확정한다. 카드가 떠 있을 때 셔터는 앞 사진을 확정한다. `close()`는 이미 썸네일을 저장하고 닫는다. 시험 구현 `proto/capture-confirm`(`6552978`)에 `saveAndNext`·`saveAndFinish`·`savedHere`·`pendingDetail`과 새 `CaptureView`가 있다.
- 진행 중인 관련 PR: #289(`fix/reading-photo-count`, S05 사진 수). 이 폴더는 기다리지 않는다(spec Decisions).
- 먼저 머지: 고칠 머지된 테스트 `ios/ChaekmeokjaTests/CaptureFlowTests.swift`, `ios/ChaekmeokjaTests/CapturePhotoLibraryTests.swift` (폴더 없는 PR, /build가 연다)

## Shape
- `CaptureModel`: `saveAndFinish()`("완료"), `saveAndNext()`("다음 쪽"), `retake()`(그대로), `close()`(그대로, 중복 막기), `savedHere`, `pendingDetail`, `showsNextPage`, `showsOriginal`·`openOriginal()`·`closeOriginal()`. 지움: `tick()`, `thumbnailProgress`, `cardShownAt`의 시간 재기
- `isShutterEnabled = card == nil && !isProcessing && !isDenied && !showsPhotoLimit`
- `CaptureView`: 미리 보기를 덮는 사진, 셔터 띠 자리의 확인 카드, 원본 보기 전체 화면, 위 닫기 X/"완료". `ConfirmButtonStyle`은 Capture 폴더 안에
- 계약: `policies.thumbnailSeconds` 칸 삭제(서버 `PolicyProperties`·`AppConfigResponse`·`application.yml`, openapi 두 사본, `conventions.md`, APIClient `AppConfig`)

## Verify
- 전체: `cd server && ./gradlew test`(단위 3), `ios/CLAUDE.md` 명령 절의 포맷 검사와 테스트 명령
- 단위별: 같은 테스트 명령에 `-only-testing:ChaekmeokjaTests/<스위트>` 또는 `-only-testing:APIClientTests/<스위트>`

## Units

### 1. 확인 카드에서 완료·다시 찍기·다음 쪽을 고른다
- Branch: confirm-card
- Depends on: none
- Done when: CAP-01(확인 카드, 완료, 다음 쪽, 닫아도 사진을 잃지 않음), CAP-02, CAP-10, REV-08
- Tests: V1, V2, V3, V4, V5, V6, V7, V8, V11, V12, V14, V16, V17, V18, V19, V20
- Touches: 앱 Features(Capture 모델·뷰)
- Risk: 중복, 작업유실, 자원소모
- Size: M
- 처음 생기는 것: `saveAndFinish`·`saveAndNext`·`savedHere`·`pendingDetail`·`showsNextPage`, 확인 카드에서 셔터 막힘, `close()` 두 번에 닫기 1번

### 2. 확인 카드의 사진을 눌러 원본을 크게 보고 고른다
- Branch: original-viewer
- Depends on: 1
- Done when: CAP-09
- Tests: V9, V10, V21, V15
- Touches: 앱 Features(Capture 모델·뷰), `docs/common/screens.md`, `docs/design/design-system.md`
- Risk: 작업유실, 데이터노출
- Size: S
- 처음 생기는 것: `showsOriginal`·`openOriginal()`·`closeOriginal()`, 원본 보기 화면

### 3. 쓰지 않는 정책 값 thumbnailSeconds를 계약에서 없앤다
- Branch: drop-thumbnail-seconds
- Depends on: 1
- Done when: P-CAP-01
- Tests: V13
- Touches: 서버 common(config, app-config 웹 계층), `docs/common/openapi.yaml`·iOS 사본, `docs/common/conventions.md`, APIClient Features(AppConfigAPI), 앱 테스트 준비(`CaptureFakes`·`UploadClientOcrFakes`·`UploadClientOcrRejectTests`의 `AppConfig` init)
- Risk: 계약
- Size: S
- 처음 생기는 것: `/app-config` 응답에 `thumbnailSeconds` 없음, `AppConfig`에 `thumbnailSeconds` 없음

## App-only
- 사진이 미리 보기를 덮는 모양, 카드 색·버튼 배치, 두 손가락 확대·두 번 눌러 1배, 위 닫기 X↔"완료" 모양(spec Deferred, 실기기 QA)

## Rejected
- 단위 1을 "모델"과 "뷰"로 나누기: 사용자 관점으로 혼자 동작하지 않는다.
- P-CAP-01 정리를 단위 1에 넣기: 서버·계약·패키지까지 넘어가 리뷰 범위가 커진다. 단위 1이 `tick()`을 지운 뒤라 앱은 이미 이 값을 읽지 않는다.

## Deferred
- spec Deferred 그대로(세션 자동 종료, 뷰 모양 테스트, 백그라운드 저장).
