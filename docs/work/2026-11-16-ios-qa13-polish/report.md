# Report: 화면 문구와 배치 다듬기 (QA13 낮음 11개, 보통 6개)

plan: [plan.md](plan.md) · Stack: #395~#403

Stopped: none
Reviewed: 2026-11-17

## Read first

- build: #387이 고칠 머지된 테스트를 또 놓쳤다. `ReviewSplitTests` "REV-04 V51", `ReviewOtherSentencesTests` "REV-14 V53"가 "N개 남기고 다음 사진"을 정확히 판정해 단위 6(honest-labels)이 5곳에서 실패한다. 옛·새 값을 둘 다 받게 고치는 #394를 열었고, 사람이 머지해 이어 갔다
- design: 로그·이벤트에 문장 본문을 남기는 곳이 없고 21은 이미 받은 값을 화면에만 그린다고 정함 (spec Decisions, 위험: 데이터노출, 묻지 않음)
- build: spec의 "고칠 머지된 테스트"가 17곳이었지만 실제로는 iOS 16개·서버 4개 파일이 부딪혔다(ReviewSelectionStartTests, LibraryModelTests, AccountDeleteTests, FailureCopyTests 등이 빠짐). 모두 #387에 넣었다
- qa: 시뮬레이터(라이트, 시드 데이터, XXXL·접근성 최대)로 Done when 16줄을 봤다. 라이트 모드 카메라 안내에서 주 버튼("다시 해 보기", "설정 열기")이 검은 바탕에 묻혀 `CameraNotice`로 묶고 다크로 그려 고쳤다(first-photo-and-camera 층). 나머지는 맞았다
- qa: 고치지 않고 본 것: S13 사진 줄이 XXXL에서 출처가 두 줄로 꺾이고 날짜와 "원본"의 높이가 어긋남(14의 범위 밖), S08 첫 열기에서 한 번 "연결되면 되짚어 볼 수 있어요"가 떴다가 다시 열면 정상(재현 안 됨)
- slice: 단위가 8개다. 서버 상한(18)과 설정 화면(07·19·20·23)은 따로 기다릴 필요가 없어 폴더를 둘로 나눴어야 했다

## Assumptions

- build: 계정 지우기 마지막 알림 본문은 "되돌릴 수 없어요", 안 올라간 사진이 있으면 뒤에 ". 올리지 않은 사진 N장도 지워져요" (spec 19가 본문만 적어, 머지된 SET-05 V25·SET-04 V17의 사진 수 안내를 남김)
- build: `ReviewCardModel.eatenLine`과 `HighlightDetailModel.dateLine` 이름은 그대로 두고 값만 날짜로 바꿈 (#387이 고친 머지된 테스트가 그 이름을 읽음)
- slice: 문서 고침(06과 08·09·10·15 규칙, `screens.md`, `conventions.md`)을 마지막 단위 하나에 모음 (V32가 문서 전체를 한 줄로 봄)
- slice: 서재 오늘의 문장 카드(IOS-19)를 출처 줄 단위 3에 넣음 (spec Decisions가 같은 SentenceCard 규칙으로 봄)
- build: 계정 지우기 화면은 뒤로 단추를 늘 숨기고 위 "취소"를 나가는 길로 둠 (spec 19가 "취소"를 위 왼쪽에 둬, 푸시 화면의 뒤로 단추와 같은 자리)
- build: S12 줄의 `sourceText`·`dateText`는 기존 `source`·`savedText`를 돌려주는 계산 속성 (머지된 테스트가 옛 이름을 읽음)
- build: S13은 사진 썸네일, 출처·날짜 한 줄, "원본" 차례로 둠 (spec 08의 "날짜는 같은 줄 오른쪽"을 따르고 "원본"은 남김)
- build: 서재 다 읽은 책·읽는 책 펼침 상태를 뷰에서 모델로 옮김. 접었다 펼 때 받은 목록을 다시 씀, 서재를 다시 받으면 읽는 책은 접고 다 읽은 책은 펼친 채면 첫 쪽을 다시 받음
- build: 내 문장 빈 상태는 목록 밖 가운데에 두되 `ScrollView`에 담아 당겨 새로 고침을 남김. 검색창 등은 다 받은 뒤 정말 0개일 때만 숨김
- build: 해보기 `screen`은 `Group { content }` 뒤에 수식어를 거는 모양 (V15 테스트가 같은 들여쓰기의 사슬 머리를 찾음)
- build: 해보기 제안 실패 제목 "제안을 만들지 못했어요"는 `.unavailable`(503, 제안 0개)에만. `.failed`(불러오기 실패)는 제목 그대로 (spec 15 "`.unavailable` 등")
- build: 진짜 카메라(`CameraController`)는 `CaptureView`가 갖고, `.task`에서 `useCameraSetup(_:)`으로 모델에 넘긴 뒤 `onAppear()`를 부름. 모델 기본값 `ReadyCameraSetup`은 늘 성공(테스트, 미리 보기). 화면 모델을 만드는 곳(S05, S08)은 그대로
- build: 시뮬레이터처럼 카메라가 없는 곳에서는 이제 검은 미리 보기 대신 "카메라를 켤 수 없어요"가 뜸
- build: 첫 사진 표시는 S05 촬영에서 사진이 큐에 들어갈 때(`ReadingModel.photoAdded()`)만 켬. S08 다시 찍기는 이미 사진을 찍은 뒤라 보지 않음
- build: 출처 줄 규칙은 SentenceCard 절이 아니라 "화면 표기"에 한 번 쓰고 SentenceCard는 그 줄을 가리킴 (한 사실은 한 곳에)
- build: "같은 뜻 같은 말"의 "모두 보기"는 "긴 문장을 펴는 버튼"으로 좁힘 (문장 길이 규칙 표의 "모두 보기"는 그대로)

## Changes

- text-limit-1000: `conventions.md` `policies` 예시의 두 상한을 단위 8이 아니라 이 단위에서 고쳤다. 머지된 `AppConfigApiTest`가 문서 예시와 서버 설정을 맞대어 봐서, 설정만 바꾸면 실패한다
- first-photo-and-camera: QA에서 라이트 모드 카메라 안내의 주 버튼이 안 보여, 권한 거절과 카메라 실패 안내를 `CameraNotice` 하나로 묶고 `.environment(\.colorScheme, .dark)`로 그렸다. `CaptureView`의 다크 환경 개수(QA9SourceTests)는 그대로 2

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 옛 앱이 하드코딩 2000으로 1001~2000자 고친 글을 보내면 422 | Medium | kept | 앱은 상한을 `GET /app-config`로 받음. 서버가 막는 것이 맞음 | text-limit-1000 |
| 상한을 내리기 전 1000자 넘게 저장된 문장 | Medium | kept | 읽기는 그대로, 고치면 422(V30). 저장된 글은 바뀌지 않음 | text-limit-1000 |
| 머지된 `My05EditAppConfigTest`가 `isIn(1000, 2000)`으로 느슨함 | Low | kept | 새 `My05AppConfigLimit1000Test`가 정확히 1000을 봄 | text-limit-1000 |
| 머지된 `Rev10ManualTextsTest` 주석·이름에 옛 값 500 | Low | kept | 단언은 새 상한에서도 맞음. 머지된 테스트는 `/build`가 못 고침 | text-limit-1000 |
| 계정 지우기 실패 뒤 나가는 길이 "취소" 하나(가장자리 밀기 꺼짐) | Medium | kept | 지우는 중 막힘은 이전과 같음. 실패하면 "취소"가 다시 켜짐 | settings-polish |
| tint를 토글 칸으로 옮겨 다른 알림 버튼이 시스템 기본색 | Medium | kept | QA13-20이 노린 효과. 다른 줄은 색을 따로 가짐 | settings-polish |
| 키보드가 올라올 때 아래 "계속" 막대 배치 | Low | kept | 스크린샷 몫 | settings-polish |
| 머지된 `SettingsPermissionTests`·`AccountDeleteTests`가 옛 문구도 받음 | Low | kept | 새 `SettingsPolishTests`가 새 문구만 받음. 머지된 테스트는 `/build`가 못 고침 | settings-polish |
| 연관 문장 줄을 VoiceOver가 문장과 출처 한 덩어리로 읽음 | Medium | kept | 누를 수 있고 꺾쇠는 숨김. 순서는 문장 → 출처로 자연스러움 | source-line |
| 책이 지워진 문장의 출처가 화면마다 다름(S16 "지운 책", S13·S12 없음) | Medium | kept | 이 층 전부터 다른 동작이고 spec 밖 | source-line |
| 긴 책 제목에 날짜가 접힘 | Medium | fixed | 날짜 `Text`에 `layoutPriority(1)` | source-line |
| 다 읽은 책을 접었다 펼 때 첫 쪽 재요청 | Medium | fixed | 받은 목록이 있으면 받지 않음. 새로 고침에서만 다시 받음 | disclosure |
| 받는 중 서재 새로 고침과 겹치면 낡은 목록이 들어감 | Medium | kept | 이 층 전부터 있던 동작, Verify 밖 | disclosure |
| 다 읽은 책 머리 버튼 접근성(화살표 읽힘, 높이) | Medium | fixed | 화살표 숨김, 최소 높이 `tapMin`, 펼침 값 | disclosure |
| 읽는 책 끝까지 받기 요청 수 상한 없음 | Low | kept | 이 층이 만든 위험 아님. 다시 펼 때 0번(V10) | disclosure |
| 내 문장 빈 상태에서 당겨 새로 고침이 사라짐 | Medium | fixed | 빈 상태를 `ScrollView`에 담고 `.refreshable` | empty-and-large-text |
| 다시 받는 동안 검색창이 떨어졌다 붙음 | Medium | fixed | `.loaded`에서 정말 0개일 때만 숨김 | empty-and-large-text |
| `.searchable` 조건부라 토글 때 목록 상태가 초기화됨 | Medium | kept | 0개 ↔ 1개 이상 넘어갈 때만. 시트·경로는 바깥에 있음 | empty-and-large-text |
| 실패 제목과 카드 안 `statusTitle`이 같은 말을 두 번 함 | Medium | kept | `statusTitle`은 머지된 `ActionSuggestLoadTests`가 판정함 | honest-labels |
| `isDone`을 문구 문자열로 가름 | Medium | fixed | `isDone`을 저장하고 문구를 거기서 만듦 | honest-labels |
| 책 추가 시트가 뜰 때 포커스를 줘도 키보드가 안 뜰 수 있음 | Low | kept | 실기기 확인 몫 | honest-labels |
| 촬영 화면이 다시 나타나면 미리 보기가 안 켜짐(`isPreviewing` 그대로라 `onChange` 안 불림) | Medium | fixed | `.task` 끝에서 `startPreview()`를 부름(여러 번 불러도 같음) | first-photo-and-camera |
| 화면이 사라진 뒤 설정이 끝나면 카메라가 켜진 채 남음 | Medium | fixed | `isVisible`일 때만 켬 | first-photo-and-camera |
| `firstPhotoStore` 기본값 `.standard`라 옛 테스트가 테스트 호스트 UserDefaults에 표시를 씀 | Medium | kept | 팁 값을 보는 테스트는 격리된 defaults를 넘김. 앱은 `.standard`가 맞음 | first-photo-and-camera |
| "다시 해 보기" 연타로 설정이 겹침 | Low | kept | 이미 붙은 입력은 그대로 둬서 해롭지 않음 | first-photo-and-camera |
| SentenceCard 머리말 "오늘의 복습 문장"이 화면("오늘의 문장")과 어긋남 | Medium | fixed | 문서 이름을 "오늘의 문장"으로 | design-rules-doc |
| :53 "사용자가 먹은 문장 본문"이 새 "먹은" 규칙과 안 맞아 보임 | Medium | kept | 화면 문구가 아닌 문서 설명. 규칙은 화면 문구에 대한 것 | design-rules-doc |
| V32가 줄 단위 문자열만 봐 느슨함 | Medium | kept | 문서 규칙 검사라 존재만 봄. 앱 문구는 단위 2~6 테스트가 봄 | design-rules-doc |

## Not tested
- text-limit-1000: 1000자 직접 입력을 확정했을 때 문장 본문이 그대로 저장되는지(REV-08, 상한은 `DraftCodec`에서만 읽음)
- text-limit-1000: 글자 수를 UTF-16 단위로 세는지 코드포인트로 세는지(이모지 같은 보충 문자)
- text-limit-1000: 1000자 넘게 저장된 문장의 목록·복습·푸시 조회와 원문 복원(`null`) PATCH
- settings-polish: 아래 여백 32pt가 탭 바와 가장 큰 글자에서 버전 줄을 다 보이게 하는지(V3은 소스만 봄, 스크린샷 몫)
- settings-polish: 토글이 실제로 강조색, 알림 버튼이 시스템 기본색으로 그려지는지(V2는 소스만 봄)
- settings-polish: 계정 지우기 화면 배치와 사진이 남았을 때 확인 본문(V26은 소스와 사진 0장만 봄)
- source-line: S13·S16에서 출처·날짜가 한 줄에 놓이는지(값만 봄, S12만 소스로 배치 확인)
- source-line: 연관 문장 줄 꺾쇠 위치와 글자 모양, VoiceOver 읽는 순서
- source-line: 책이 없는 문장의 날짜만 있는 줄
- disclosure: 머리 버튼·"접기" 버튼이 모델을 부르고 조건대로 보이는지(소스 문자열과 모델만 봄)
- disclosure: 서재 새로 고침 뒤 펼침 상태, 받는 중 새로 고침과 겹칠 때
- empty-and-large-text: 서재 빈 상태 카드가 사라졌는지(V14는 `ContentUnavailableView` 식 안만 봄)
- empty-and-large-text: 가장 큰 글자에서 `ViewThatFits`가 실제로 위아래로 바뀌는지, 검색창이 화면에서 숨는지(스크린샷 몫)
- empty-and-large-text: "서재로 가기"가 서재 탭으로 옮기는지(소스만 봄)
- honest-labels: S15 체크 원이 실제로 켜지고 VoiceOver가 상태를 읽는지, 원이 보기 전용인지(소스 문자열과 모델만 봄)
- honest-labels: 책 추가 자동 고침 꺼짐과 제목 칸 커서(소스만 봄), 사진 1장일 때 "마치기", `.failed` 제목
- first-photo-and-camera: 팁 카드와 카메라 실패 화면이 상태에 묶였는지, "다시 해 보기" 성공 뒤 미리 보기가 켜지는지(V23·V25는 소스 문자열만 봄, 스크린샷 몫)
- first-photo-and-camera: 진짜 `CameraController.configure()`가 실기기에서 성공하고 실패를 알리는지(가짜 설정만 씀)
- design-rules-doc: 문서 규칙과 실제 앱 문구가 맞는지(V32는 문서에 문자열이 있는지만 봄), 접기 화살표 방향
