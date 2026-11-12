# Report: 촬영 확인 카드 (찍은 사진을 보고 저장할지 고르기)

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first
- design: 확인 카드가 떠 있을 때 위 닫기는 사진을 저장하고 닫는다. 고르지 않은 사진은 메모리에만 두어 앱이 종료되면 그 한 장은 사라진다 (spec Decisions, 위험: 작업유실)
- design: "완료"·"다음 쪽"·위 닫기를 빠르게 두 번 눌러도 한 장만 저장한다 (spec Decisions, 위험: 중복, 묻지 않음)
- design: 외 2개는 spec Decisions (`thumbnailSeconds` 계약 삭제, 이어 찍기 한도)
- build: 먼저 머지한 #290이 머지된 테스트의 판정 줄(V20·V72 삭제, V21 대조군, V22 경계 한 줄, V28 확정 입력)을 바꿨다(사람 "머지해")
- build: spec 밖으로, 저장이 진행되는 동안 위 닫기는 저장이 끝난 뒤 닫고(실패하면 남음) 셔터와 "다시 찍기"는 막는다. 원본 보기는 저장 중에도 열려 있고 성공해야 닫힌다 (리뷰 지적, 위험: 작업유실)

## Assumptions
- slice: V12·V19는 지금 코드(`close()`가 썸네일을 저장, 흐림 카드에서 셔터 막힘)가 이미 같은 결과를 낸다. 처음 생기는 단위가 없어 새 이름을 거치는 단위 1에 둔다 (spec Verify)
- slice: V15(개인정보)는 원본 보기 상태(V9)를 포함하므로 단위 2에 둔다 (위험: 데이터노출)
- slice: 서버 V13 판정(응답에 칸 없음)은 서버 인수 테스트, `AppConfig` 디코딩 판정은 APIClient 테스트로 나눈다

- confirm-card: 확인 카드를 저장한 뒤 실패 문구(`message`)를 지운다. spec에 없지만 저장에 성공한 뒤에도 "사진을 저장하지 못했어요"가 남지 않게 한다
- confirm-card: 위 닫기를 "다음 쪽"·"완료" 저장 중에 누르면 저장이 끝난 뒤 닫는다. 실패하면 닫지 않고 카드와 문구를 남긴다 (위험: 작업유실)
- confirm-card: 저장 중에는 셔터를 막는다(`isSaving`). 카드를 먼저 지우므로 `card == nil`만으로는 저장 중 셔터가 켜졌다 (위험: 작업유실)
- confirm-card: 단위 1의 확인 카드 사진은 누를 수 없다. 원본 보기(CAP-09)는 단위 2에서 붙인다

- original-viewer: 확인 카드 저장 중에는 원본 보기와 사진(`cardImage`)을 그대로 두고, 성공했을 때만 닫는다. 실패하면 원본 보기가 열린 채 실패 문구를 보인다 (위험: 작업유실)
- original-viewer: 원본 보기 안에도 실패 문구("사진을 저장하지 못했어요")를 버튼 위에 보인다
- original-viewer: 큐 쓰기 실패를 앱 로그(category `capture`)에 고정 문구 "사진을 저장하지 못함"으로 남긴다. V15 대조군이 이 글자를 본다. 오류 설명은 경로가 들 수 있어 남기지 않는다 (위험: 데이터노출)

- original-viewer: 저장 중에는 "다시 찍기"(`retake()`)를 무시한다. 다시 한 리뷰의 지적이지만 바로 앞 고침이 만든 회귀(원본 보기가 저장 중에도 열려 버튼이 눌림)라 한 줄 가드로 막았고, 리뷰를 한 번 더 돌리지 않았다 (위험: 작업유실)

- drop-thumbnail-seconds: 머지된 `docs/work/2026-11-05-photo-capture/spec.md` 정책 표의 P-CAP-01 줄은 그대로 둔다. 머지된 폴더는 고치지 않는다(docs/CLAUDE.md). 이 폴더 spec이 (결번)을 적는다
- drop-thumbnail-seconds: 옛 응답 예시 JSON에 `thumbnailSeconds`가 든 APIClient 테스트 7개는 고치지 않는다. 모르는 칸은 무시되고, 옛 응답 호환 예시로도 쓸모가 있다

## Changes
- drop-thumbnail-seconds: 준비 고침 — `CaptureFakes.config`의 `thumbnailSeconds` 인자와 `UploadClientOcrFakes`·`UploadClientOcrRejectTests`의 `AppConfig(thumbnailSeconds: 2.5, …)` 인자를 뺐다. init에서 인자가 사라져 컴파일되지 않는다(spec Decisions "고칠 머지된 테스트(준비)")


## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 저장 중 위 닫기가 저장 결과를 기다리지 않고 닫아, 쓰기가 실패하면 사진을 잃음 (리뷰 ①·②) | Medium | fixed | 저장 중이면 끝난 뒤 닫고, 실패하면 남는다. 데이터(사진)를 잃는 일이라 고친다 | confirm-card |
| 저장 중 셔터가 켜져 새 사진과 앞 사진이 섞임 (리뷰 ①·②) | Medium | fixed | `isShutterEnabled`가 저장 중을 본다. 한 장을 잃는 일이라 고친다 | confirm-card |
| `isClosing`이 다시 꺼지지 않음 (리뷰 ①·②) | Low | kept | 모델 하나가 화면 하나이고 `finish()` 뒤 화면이 사라진다. 닫지 못하는 경로가 생기면 다시 본다 | confirm-card |
| 저장 중 경쟁 테스트 둘이 spec에 없는 동작을 기존 ID(CAP-01 V20, V1)로 붙임 (다시 한 리뷰 ②) | Medium | kept | 다시 한 리뷰의 새 지적이라 고치지 않는다. V20(중복)·V1(셔터 막힘)을 넓힌 경우로 보고 같은 ID를 썼다. `/ship` 대조는 같은 ID의 테스트가 둘 있는 것으로 본다 | confirm-card |
| 저장 중 닫기 실패 쪽 테스트가 `async let` 시작 순서에 기대 수정 경로를 안 타고도 통과할 수 있음 (다시 한 리뷰 ②) | Medium | kept | 다시 한 리뷰의 새 지적. 대조군은 게이트로 결정적이고, 구현 전 실행에서 실패 쪽도 실패한 것을 봤다(닫기 1번) | confirm-card |
| `uploadQueue`가 nil이면 `closesAfterSave`를 처리하지 않음 (다시 한 리뷰 ①) | Low | kept | 큐가 nil인 것은 프리뷰 구성뿐 | confirm-card |
| 원본 보기에서 저장 실패 때 원본 보기를 내렸다 올려 화면이 다시 뜨지 않을 수 있음 (리뷰 ①·②) | Medium | fixed | 저장 중에는 원본 보기와 사진을 두고 성공했을 때만 닫는다 | original-viewer |
| 저장 중 원본 보기의 "다시 찍기"가 사진을 지워, 저장이 실패하면 사진 없는 카드가 남음 (다시 한 리뷰 ①·②) | Medium | fixed | 앞 고침이 만든 회귀. `retake()`가 저장 중에는 아무것도 하지 않는다 | original-viewer |
| `thumbnailSeconds` 응답 칸 삭제가 깔린 옛 빌드를 깨는가 (리뷰 ②, 위험: 계약) | Medium | kept | spec Decisions: 스토어에 나간 앱이 없고 시험 빌드는 이 칸을 optional로 읽는다. 옛 빌드 방향은 테스트하지 않는다 | drop-thumbnail-seconds |
| 캐시에 저장된 옛 `AppConfig`(키 포함)를 새 코드가 읽는가 (리뷰 ②) | Low | kept | 합성 `Codable`은 모르는 키를 무시한다 | drop-thumbnail-seconds |
| 배포 설정에 `thumbnail-seconds` override가 남으면 (리뷰 ②) | Low | kept | 저장소 안 참조 없음. 모르는 키는 바인딩이 무시한다 | drop-thumbnail-seconds |
| 원본 보기 확대에 이동과 상한이 없음 (리뷰 ②) | Low | kept | spec은 확대, 1배 미만 금지, 두 번 눌러 1배만 요구한다. 실기기 QA로 본다 | original-viewer |
| 확대 상태가 뷰 `@State`라 다시 열면 1배 (리뷰 ①) | Low | kept | 동작상 문제 없음 | original-viewer |
| 셔터 처리 중 닫으면 닫힌 모델에 카드가 뒤늦게 뜸 (다시 한 리뷰 ①·②) | Low | kept | 고르기 전 사진이라 저장하지 않는다. spec과 맞다 | confirm-card |

## Not tested
- confirm-card: V2의 "시계를 옮겨도 저장 안 됨"은 시계를 보는 코드가 없어져 자동 저장을 되돌려도 잡지 못할 수 있다. 자동 저장이 없다는 보장은 `tick()`을 지운 데서 나온다
- confirm-card: 저장에 성공한 뒤 `message`가 지워지는지, `uploadQueue == nil`, 셔터 처리 중 닫기는 테스트하지 않는다
- confirm-card: `CaptureView`의 연결(어느 버튼이 어느 함수를 부르는지, 위 X↔"완료" 전환)은 테스트하지 않는다. spec Deferred, 실기기 QA
- original-viewer: 뷰 연결(`fullScreenCover` 바인딩, "크게 보기", 확대 제스처, 원본 보기 버튼 모양과 실패 문구)은 모델 값만 본다. spec Deferred, 실기기 QA
- original-viewer: 흐림 카드에서 `openOriginal()`이 열리지 않는 것은 테스트에 없다(코드는 `card == .thumbnail`로 막는다)
- original-viewer: V15 로그 대조군은 `OSLogStore`를 기다려 읽는다. 시뮬레이터에 따라 느리거나 불안정할 수 있다
- original-viewer: 저장이 진행되는 동안 원본 보기와 `cardImage`가 남는지, 저장 중 "다시 찍기"가 무시되는지는 테스트하지 않는다(V21은 끝난 뒤 상태만 본다)
- drop-thumbnail-seconds: 깔린 옛 시험 빌드가 칸 없는 응답을 받았을 때의 동작, 캐시의 옛 `AppConfig` 디코딩, 설정에 키가 남았을 때 기동은 테스트하지 않는다
- drop-thumbnail-seconds: iOS V13(`AppConfigThumbnailSecondsTests`)의 구현 전 실패는 이 세션에서 따로 돌려 보지 않았다(서버 V13은 구현 전 실패를 봤다). `/ship` red 검사가 본다
