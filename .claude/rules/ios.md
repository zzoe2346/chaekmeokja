---
paths:
  - "ios/**"
---

# iOS (SwiftUI 앱)

루트 `CLAUDE.md`에 더해, `ios/`에서 일할 때 지키는 규칙이다. 테스트는 `ios-tests.md`.

사람이 화면을 바꾸라고 하면 그 요청이 이 파일의 모양 규칙보다 먼저다. 요청대로 고치고, 이 파일과 어긋나게 된 줄은 같은 PR에서 고친다.

## 볼 문서

| 무엇 | 문서 |
| --- | --- |
| 화면 목록 | `Chaekmeokja/DebugOnly/Screen.swift`의 `Screen` enum. `-screen <case>`로 바로 연다 |
| 화면 동작(완료 기준) | 사람의 요청과 PR 본문의 완료 기준 |
| 색·글자·간격·컴포넌트 | `Packages/DesignSystem`(토큰과 컴포넌트), 컴포넌트 갤러리 |
| 화면 모양·말투·동작의 디자인 기준 | Claude Design 캔버스 https://claude.ai/artifact/74RvDq63GZ9EouZNxkhZPY (보드 Readme·Behaviors·Voice). 아래 "화면 모양"과 "말"은 그중 코드에 들어간 것이다. 캔버스와 코드가 다르면 코드와 이 파일이 먼저이고, 캔버스는 다음 이슈의 근거다(`docs/README.md` 우선순위) |
| 주고받는 데이터 | `server/openapi.yaml`(서버가 만든다), 서버 `ErrorCode`(에러 코드), `.claude/rules/server.md` "API 규칙" |

## 화면 만들기

- 동작은 요청과 PR 본문의 완료 기준을 따른다. 빈 상태·로딩·에러도 완료 기준 문구와 컴포넌트로 만든다.
- 화면을 만들기 전에 `DesignSystem` 패키지의 `Components/`에서 같은 일을 하는 부품을 먼저 찾는다. 있으면 그것을 쓰고, 모자라면 그 부품을 넓힌다. 새로 만들면 왜 있는 부품으로 안 되는지 PR 본문에 적는다.
- 시스템 글꼴, SF Symbols, 표준 탭 바·내비게이션·시트를 쓴다. 강조색은 AccentColor.
- 화면은 `DSColor` 토큰만 쓰고 색 값이나 시스템 색(`Color(.system…)`, `.secondary`, `UIColor.systemGray…`)을 직접 쓰지 않는다. 토큰 값의 기준은 캔버스 `sot.css`, 값은 `DesignSystem` 에셋(라이트·다크·대비 증가)에 둔다.
- `List`·`Form` 화면은 `.dsListBackground()`로 종이색 바탕을 깔고, 카드·묶음 면은 `.dsCardShadow()`(라이트만)를 붙인다. `.dsCardShadow()`는 카드를 한 덩어리로 합쳐 그림자를 그린다. 카드에 SwiftUI `.shadow`를 직접 붙이지 않는다(안의 글자·칸마다 그림자를 그려 스크롤이 무거워진다). 그 밖의 그림자는 `DSShadow` 토큰(`.cover` 홈 큰 표지, `.shelfBook` 책장 표지)을 `.dsShadow(_:)`로만 쓴다.
- 화면은 글꼴을 직접 고르지 않고(`.font(.`) 글자 역할 `.dsTextStyle(...)`(`DSTextStyle`)을 쓴다. `FontSourceTests`가 `Features/`에서 막는다.
- 예외로 본명조(`DSFont`)는 사용자가 남긴 문장 본문(highlight)과 큰 제목 글자 역할 `brandTitle`(탭 큰 제목 `.tabTitle`, 로그인·업데이트·독서 끝 같은 머리 제목)에만 쓴다. 탭 윗줄 제목(`.tabTitle`, 홈 앱 이름 `AppWordmark` 포함)은 모두 본명조 900 24pt(`DSTextStyle.tabTitle`)다. 900 글꼴 파일은 앱 이름과 탭 제목 글자만 담으니 탭 제목을 바꾸면 글자를 더한다(`TabTitleGlyphTests`). 홈 히어로 책 제목은 `coverTitle`(SemiBold 24). 문장은 `.sentenceStyle(...)`이나 `SentenceText`로만 쓰고 `Font.custom`을 화면에서 직접 부르지 않는다. 글꼴 파일과 라이선스(`OFL.txt`)는 `Packages/DesignSystem/Sources/DesignSystem/Resources/Fonts/`에 둔다.
- 화면 문구에는 중앙점을 쓰지 않는다.
- 라이트·다크·대비 증가, 큰 글자 크기에서 깨지지 않게 만든다.

## 화면 모양

아래 표는 화면에서 쓸 부품이다. 화면이 지금 어떻게 생겼는지의 기준은 코드와 스크린샷이고, 여기에 적지 않는다.

| 무엇 | 쓸 것 | 막는 테스트 |
| --- | --- | --- |
| 탭 큰 제목 | `.tabTitle(_:)` 하나. 본명조 `brandTitle` 글자만 왼쪽에 그린다. 그림·아이콘·움직임을 붙이지 않는다. 접힌 작은 제목과 뒤로 가기 이름은 시스템 `navigationTitle` | `TabTitleSourceTests`, `DSTabTitleTests` |
| 바탕 | 화면 바탕은 `DSColor.bg` 하나로 칠한다. 값은 `DesignSystem` 에셋에 있다. 바꿀 때는 `bg` 토큰 값만 바꾸고 화면은 고치지 않는다 | |
| 세션 세 단계 | 독서 중 → 되짚어 보기 → 독서 끝은 전체 화면 하나(`SessionFlowView`) 안에서 단계만 바뀐다. 단계마다 새 화면을 띄우거나 밀어 넣지 않는다 | `WrapProtoSourceTests` |
| 카드 소제목 | 카드 안 맨 위 `DSCardTitle`. 목록 화면은 `Section { DSCardTitle(…) … }`. 카드 밖 `DSSectionHeader`는 한 장 결산(`SummaryView`), 문장 탭 목록 머리(책 거르기), 공유 시트(`FinishShareSheet`)에만 | `LibrarySectionHeaderTests` |

### 본문 버튼

| 무엇 | 쓸 것 |
| --- | --- |
| 지금 할 일(다시 해 보기, 설정 열기) | 캡슐 `.dsCapsule()`. 라벨은 아이콘을 붙인 `Label`. 꽉 찬 캡슐(`.filled`)은 그 칸에서 가장 중요한 하나만. 예외: 제목 칸 안 "검색"은 칸이 좁아 아이콘 없이 글자만(`DSBusyText`) |
| 목록 펼치기·접기 | 목록 끝 줄 `DSDisclosureRow`(이름, 개수, 꺾쇠 ⌄·⌃) |
| 다른 화면·시트로 가기 | 목록 끝 줄 `DSNavRow`(오른쪽 꺾쇠 ›). 줄 끝 꺾쇠는 `DSChevron` |
| 덜 쓰는 길(건너뛰기, 직접 입력하기, 실행 취소) | 글자 버튼 `.dsText()`. 아래 막대(`dsBottomBar`)와 토스트·띠 안에서만 |

- 본문에 강조색 글자만 있는 버튼("책 보기", "N개 더 보기")을 새로 만들지 않는다. `CapsuleScreensSourceTests`가 옮긴 화면을 본다.
- 돌림표는 DS 부품으로만 그린다. 버튼 글자 옆은 `DSBusyLabel`, 아이콘 자리는 `DSBusyIcon`, 카드 안 기다림 줄은 `DSLoadingRow`. 돌 때와 안 돌 때 크기가 같아 글자가 밀리지 않는다. 화면에서 `ProgressView(`를 직접 쓰지 않는다(`SpinnerSourceTests`, `BusySizeTests`).

### 알림창과 오류

알림창은 두 가지만 쓴다. 서버·연결 실패는 알림창으로 띄우지 않고 화면 안에 보인다.

- 창은 `DSAlert.swift`의 부품으로만 띄운다. 가운데 알림창은 `.dsAlert`, 쓰던 것을 버리고 닫을지 묻는 창은 `.dsCloseConfirm`. `.alert(`·`.confirmationDialog(`를 직접 쓰면 `SharedDialogSourceTests`가 막는다.
- 지울 대상이 있으면 `.dsAlert(item:)`으로 넘기고 버튼은 넘겨받은 대상을 쓴다. 창이 닫히며 화면 모델의 값이 먼저 비기 때문이다.
- 오류 한 줄은 `DSErrorHost(문구) { error in … }`에서 받아 놓는다. 움직임은 이 부품이 맡는다. `DSInlineError`는 화면에서 만들 수 없다(컴파일이 막는다). 줄과 함께 밀리는 버튼이나 목록을 그 안에 둔다.

| 무엇 | 쓸 것 |
| --- | --- |
| 확인 | 되돌릴 수 없는 일 전(지우기, 버리기, 로그아웃, 독서 취소, 계정 지우기). "취소" + destructive 동사. 독서 취소만 "계속 읽기" + "취소하고 지우기"("취소"가 겹쳐서) |
| 막힘 안내 | 지금 할 수 없는 이유(사진 한도, 올리는 중 로그아웃, 열린 독서가 있는 책 지우기, 메일 계정 없음). "닫기" + 있으면 다음 할 일 하나 |
| 화면 전체를 못 불러옴 | `LoadFailedState`(제목, 본문, "다시 해 보기") |
| 버튼·입력 동작 실패 | 그 버튼이나 칸 곁 `DSErrorHost`. 상세에서 지우기 실패와 독서 취소 실패도 여기 |
| 뒤에서 한 일 실패(토글, 목록 스와이프, 감상 저장) | 가운데 캡슐 `.dsNotice(_:tone: .failure)`. 확인(서랍에 넣었어요)도 같은 캡슐(`.done`). 앱 루트의 `DSNoticeCenter` 하나가 시트 위에서도 같은 자리에 띄운다. 아래 띠 `.dsToast`는 실행 취소 버튼이 붙을 때만 |

- 예외는 Debug 빌드의 입력 알림창 "개발용 로그인"(`SignInView`, `#if DEBUG`) 하나다.
- 실패 문구는 `ErrorText.message(for:failed:on:)`를 거친다. 연결 실패면 연결 문구("인터넷에 연결되어 있지 않아요")가 나온다. 서버 `message`는 화면에 쓰지 않는다.

### 말

- 문구 원본은 `Localizable.xcstrings`(ko). 같은 말은 키 하나.
- 앱 이름은 "인생문장"(붙여 씀). 코드 이름(`Chaekmeokja`, 번들 ID)은 그대로다.
- 쓰지 않는 옛 말. 카탈로그 ko 값에 다시 넣지 않는다(`RemainingCopyTests`, `ReviewStripCopyTests`가 일부를 막는다).

| 옛 말 | 지금 말 |
| --- | --- |
| 먹은 문장, 오늘 먹은 문장 | 남긴 문장, 이번 독서에서 남긴 문장 |
| 소화 중이에요, 소화가 끝나면 | 문장을 찾고 있어요, 다 읽으면 |
| 오늘의 독서 | 이번 독서("오늘의 문장"과 날짜 줄 "오늘"은 된다) |
| 이번 독서 사진 N장, N번째 사진이에요 | 사진 N장, N번째 사진 |
| 탭해서 원본 보기 | 원본 보기 |
| 책먹자(화면 문구의 앱 이름) | 인생문장 |

## 앱이 책임지는 것

서버가 검사하지 않고 앱만 지키는 규칙이 있다. 놓치면 데이터를 잃는다.

- 정책 숫자는 `GET /app-config`에서 받고 캐시한다. 앱 버전이 최소 지원 버전보다 낮으면 업데이트 화면(S19)만 보여 준다.
- 사진 전처리: HEIC → JPEG, 긴 변 2048px, 페이지 영역 보정, 흐림 점수.
- 사진은 앱 전용 폴더에 저장하고 사진 앱에는 저장하지 않는다(P-CAP-05, P-CAP-06).
- 업로드는 백그라운드로, 실패하면 기기에 남겨 다시 올린다. 사진마다 `Idempotency-Key`를 만들어 둔다(CAP-04, CAP-05, P-CAP-03).
- 안 올라간 사진이 있으면 되짚어 보기 "마치기"와 로그아웃을 막는다(REV-15, SET-04).
- 사진 썸네일은 앱이 만든다. 기기에 있는 사진을 줄여 쓰고, 없으면 `GET /photos/{photoId}/image`로 원본을 받아 줄여 캐시한다. 서버는 썸네일을 만들지 않는다(결정 D11, `docs/decisions/README.md`).

## 정한 것

| 무엇 | 정한 것 | 근거 |
| --- | --- | --- |
| 최소 iOS | 26.0. Liquid Glass를 `if #available` 없이 쓴다 | ADR 0027 |
| 프로젝트 | 기본 `Chaekmeokja.xcodeproj`, 동기화 폴더. 앱 `Chaekmeokja`, 번들 ID `com.chaekmeokja.app`, 보이는 이름 "인생문장". Debug는 `com.chaekmeokja.app.dev`, "인생문장 개발"이라 정식 앱과 함께 깔린다 | ADR 0028, SEO-167, SEO-200 |
| 패키지 | 로컬 패키지 `Packages/DesignSystem`(토큰, 컴포넌트)과 `Packages/APIClient`(클라이언트, 에러 코드, 토큰 갱신). 화면은 앱 타깃 `Chaekmeokja/Features/` | ADR 0028 |
| 상태 관리 | 서버 데이터(문장, 책)는 `AppModel`이 만드는 `DataStore`(`DataStore/`, `@MainActor @Observable`) 하나가 갖고 앱 루트가 `.environment`로 내린다. 화면(View)은 `@Environment(DataStore.self)`로 받아 화면 모델 init에 넘기고, `appModel.dataStore`를 꺼내지 않는다. 화면마다 `@MainActor @Observable` 화면 모델은 화면 상태(로딩, 저장 중, 에러 문구, 입력)만 갖고 데이터는 `DataStore`에서 ID로 읽는다. `DataStore`는 `APIClient`를 프로토콜로 받는다. TCA 같은 구조 라이브러리는 쓰지 않는다 | ADR 0029, ADR 0038 |
| API 클라이언트 | 서버 OpenAPI에서 `swift-openapi-generator` 빌드 플러그인이 `APIClient` 안에서 만든다 | ADR 0030 |
| 포맷·린트 | `swift-format`(Xcode 툴체인), `--strict`. 설정은 `.swift-format` 하나 | |
| 테스트 | Swift Testing, 시뮬레이터에서 테스트 계획 `Chaekmeokja` 하나가 앱 테스트와 패키지 테스트를 같이 돌린다 | |
| 루트 상태 | 앱 루트 `AppModel`(`App/`)이 시작 분기와 로그인 상태를 갖고 `.environment`로 내린다. `APIService.events`를 듣고 `login`·`logout`을 부르는 곳은 여기 하나 | |
| 업로드 큐 | `AppModel`이 갖는 `Upload/UploadQueue`(actor) 하나. 사진마다 `Photos/<userId>/<key>/`의 `photo.jpg`+`meta.json`, 폴더 목록이 곧 큐. 저장소 PUT만 백그라운드 `URLSession` | |
| 화면 사이 데이터 | 고치기·지우기 응답으로 `DataStore`를 바로 고치고, 같은 데이터를 보이는 화면은 다시 받지 않고 바로 바뀐다. 서버가 세는 값(책별 문장 수 등)은 "오래됨"으로 표시하고 그 값을 보이는 화면이 다시 보일 때 받는다. 늦은 응답은 `DataStore`의 요청 번호가 막는다 | ADR 0038 |
| CI | `ios-ci`가 개발 Mac 셀프 호스티드 러너에서 포맷 검사와 테스트를 돌린다 | ADR 0031 |
| 움직임 | 곡선, 전환, 동작 줄이기는 `DesignSystem`의 `DSMotion.swift` 하나에서만 만든다. 아래 "움직임" | ADR 0039 |

- 원격 Swift 패키지는 로컬 패키지의 `Package.swift`에만 둔다. 앱 프로젝트에 직접 붙이지 않는다. 새 패키지는 PR에 이유와 저장소를 `owner/repo`로 적는다(예: `apple/swift-openapi-runtime`). `Package.swift`를 고치면 `pr-check`가 block.
- 새 로컬 패키지는 프로젝트의 패키지 참조와 `Packages` 그룹(파일 목록) 둘 다에 넣는다. 파일 목록에 없으면 테스트 계획이 그 패키지 테스트를 소리 없이 건너뛴다.
- `.swift-format`과 `Chaekmeokja.xctestplan`은 채점 파일이다. 고치면 `pr-check`가 block한다.

## 움직임

화면과 디자인 시스템 부품은 곡선 이름이나 숫자를 쓰지 않는다. `MotionSourceTests`가 `Features/`와 `DesignSystem`(`DSMotion.swift` 빼고)에서 `withAnimation(`, `.animation(`, `.smooth`, `.snappy`, `.easeOut`, `.spring(` 직접 사용을 막는다. 곡선이 아닌 줄만 그 테스트의 `allowed`에 이유와 함께 둔다.

| 무엇 | 쓸 것 |
| --- | --- |
| 화면 사이 이동 | 시스템 기본(밀어 넣기, 시트). 예외: 홈과 서재의 책 표지 → 책 상세는 확대 전환(`bookZoomSource`, `.dsZoomDestination`) |
| 상태를 바꾸는 쪽(버튼, 모델 함수) | `DSMotion.perform { }`. 누름·체크는 `DSMotion.perform(DSMotion.press) { }`, 옆으로 넘김은 `gentle` |
| 값을 따라 다시 그리는 쪽 | `.dsAnimation(value:)` |
| 불러오는 중, 실패, 빈 상태, 내용 | `.dsPhaseTransition(model.phase)`, 빈 상태까지는 `.dsPhaseTransition(model.phase, isEmpty)` |
| 나타나고 사라지는 덩어리 | `.transition(DSTransition.fade / .rise / .reveal / .page(forward:))` |
| 면 전체가 눌리는 카드·줄 | `.dsPressable()` |

- 화면 안에서 보이는 것이 바뀌면 움직인다. 한 번의 상태 변화에는 한 번의 움직임(바깥과 안쪽이 겹쳐 두 번 흐려지지 않게).
- 누르면 바로 반응한다. 화면 모델이 먼저 바꾸고 실패하면 되돌린다. `DataStore`는 응답으로만 고친다(ADR 0038).
- 동작 줄이기는 위 도구가 흐려짐으로 바꾼다. 화면에서 `accessibilityReduceMotion`으로 갈래를 만들지 않는다.
- 시트에서 다른 전체 화면(세션 화면)을 띄울 때는 시트를 닫고, 다 닫힌 뒤(`onDismiss`) 띄운다. 두 움직임이 겹치지 않는다.

## 명령

`ios/`에서 돈다. 사람과 에이전트는 "iPhone 17"을 쓰고, CI(`.github/workflows/ios-ci.yml`)는 따로 만든 "iPhone 17 CI"를 쓴다. 같은 시뮬레이터를 쓰면 CI가 테스트 앱을 깔며 QA 중인 앱을 끈다.

| 무엇 | 명령 |
| --- | --- |
| 빌드 | `xcodebuild build -project Chaekmeokja.xcodeproj -scheme Chaekmeokja -destination 'platform=iOS Simulator,name=iPhone 17' -skipPackagePluginValidation` |
| 테스트 | `xcodebuild test -project Chaekmeokja.xcodeproj -scheme Chaekmeokja -testPlan Chaekmeokja -destination 'platform=iOS Simulator,name=iPhone 17' -resultBundlePath build/test.xcresult -skipPackagePluginValidation` |
| 포맷 검사 | `swift format lint --strict --recursive --configuration .swift-format Chaekmeokja ChaekmeokjaTests Packages` |
| 포맷 고치기 | `swift format --in-place --recursive --configuration .swift-format Chaekmeokja ChaekmeokjaTests Packages` |

- 테스트 명령은 `build/test.xcresult`가 이미 있으면 실패한다. 다시 돌리기 전에 `rm -rf build/test.xcresult`.
- worktree에서는 빌드·테스트 명령에 `-derivedDataPath build/DerivedData`를 붙인다. 빌드 결과가 그 worktree 안에 남아 worktree와 함께 지워진다. 붙이지 않으면 worktree마다 `~/Library/Developer/Xcode/DerivedData`에 폴더가 쌓인다.
- 테스트는 `timeout 1800`을 앞에 붙여 돌린다. 전체(앱과 패키지 테스트)는 보통 10분 안에 끝난다. 시간이 넘었거나 CPU 0%로 출력이 멈췄으면, 앞 실행이 남긴 `testmanagerd`가 시뮬레이터를 잡고 있는 것이다. `pkill -9 -x testmanagerd`, `xcrun simctl shutdown 'iPhone 17'`, `xcrun simctl boot 'iPhone 17'` 뒤 다시 돌린다.

## 띄워 보기

- 화면을 바꿨으면 `verify` 스킬(`.claude/skills/verify/SKILL.md`)로 시뮬레이터에 띄워 스크린샷을 보인다. `-screen`, `-state`, 카탈로그, 갤러리 명령이 거기 있다.
- 화면의 모양이나 움직임을 바꾼 PR에는 전후 화면을 댓글로 단다(`verify` 스킬 "PR에 전후 화면 달기").
- 실기기 개발 앱은 `/device`.
- 새 화면을 만들면 `Screen`에 case를 더하고 `ScreenLaunch`에서 연다. `ScreenLaunchTests`가 case마다 열리는지 본다. `ScreenCatalog.entries`에도 `.standard` 줄 하나를 더한다(`verify` 스킬 "상태와 카탈로그").
- 새 컴포넌트 파일은 `ComponentGallery`에 칸 묶음을 더한다. `ComponentGalleryCoverageTests`가 파일마다 본다.
- 새 상태는 `ScreenState`에 case를 더하고 `ScreenCatalog.entries`에 줄을 더한다. 순서는 `verify` 스킬 "새 상태를 더하는 법".

## 빌드

- 빌드와 실행은 Mac의 Xcode에서만 된다. Linux 클라우드 세션에서는 코드를 고칠 수만 있고 빌드는 확인할 수 없다. 그럴 때는 빌드를 확인하지 못했다고 말한다.
