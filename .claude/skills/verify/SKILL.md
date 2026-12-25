---
name: verify
description: 바꾼 것을 실제로 띄워 확인한다. iOS 화면은 시뮬레이터에 깔아 `-screen`으로 열고 라이트·다크 스크린샷을 찍는다. 서버·워커는 로컬에서 띄워 요청을 보낸다. 화면이나 응답을 바꾼 뒤, 커밋 전에 쓴다.
---

# verify

테스트가 통과해도 화면이 틀릴 수 있다. 바꾼 것을 띄워서 본 것을 증거(스크린샷, 응답)로 보인다.

## 언제

- iOS 화면·컴포넌트·문구를 바꿨을 때: 아래 "iOS 화면".
- 서버 응답이나 워커 처리를 바꿨을 때: 아래 "서버와 워커".
- 글(문서, 규칙)만 바꿨을 때는 쓰지 않는다.

## iOS 화면

명령은 `ios/`에서 돈다. 빌드 명령은 `.claude/rules/ios.md` "명령".

1. 빌드한다(`-derivedDataPath build/DerivedData`를 붙인다).
2. 시뮬레이터에 깐다.
3. 바꾼 화면을 `-screen <case>`(필요하면 `-state <상태>`)로 연다.
4. 라이트와 다크 스크린샷을 찍어 읽고, 사람에게 보인다. 글자 크기에 닿는 변경이면 가장 큰 글자도 찍는다.
5. 요청과 다르면 고치고 3부터 다시 한다. 같은 확인이 3번 실패하면 멈추고 사람에게 무엇이 안 되는지 말한다.

다크 전환: `xcrun simctl ui 'iPhone 17' appearance dark`. 끝나면 `light`로 되돌린다.

`-screen <case>`(Debug 빌드만): 로그인 없이 가짜 데이터로 그 화면을 바로 연다. case 목록은 `Chaekmeokja/DebugOnly/Screen.swift`, 가짜는 테스트와 같이 쓰는 `DebugOnly/Fakes/`. `-screen gallery`는 컴포넌트 보기. Release에는 들어가지 않는다(가짜는 Release 설정의 `EXCLUDED_SOURCE_FILE_NAMES = *Fakes.swift`로 빼고, 나머지는 `#if DEBUG`). 가짜 파일 이름은 `Fakes.swift`로 끝낸다.

| 무엇 | 명령 |
| --- | --- |
| 시뮬레이터 빌드 | 위 빌드 명령에 `-derivedDataPath build/DerivedData` |
| 설치 | `xcrun simctl install 'iPhone 17' build/DerivedData/Build/Products/Debug-iphonesimulator/Chaekmeokja.app` |
| 화면 열기 | `xcrun simctl launch --terminate-running-process 'iPhone 17' com.chaekmeokja.app.dev -screen library`(홈 탭). 서재 탭 책장은 `-screen shelf` |
| 스크린샷 | `xcrun simctl io 'iPhone 17' screenshot build/library.png` |
| 실기기 빌드 | `xcodebuild build -project Chaekmeokja.xcodeproj -scheme Chaekmeokja -destination 'generic/platform=iOS' -derivedDataPath build/DerivedData -allowProvisioningUpdates -skipPackagePluginValidation` |
| 실기기 설치 | `xcrun devicectl list devices`로 기기 ID를 보고 `xcrun devicectl device install app --device <ID> build/DerivedData/Build/Products/Debug-iphoneos/Chaekmeokja.app` |
| 실기기 화면 열기 | `xcrun devicectl device process launch --device <ID> com.chaekmeokja.app.dev -screen library` |

## 상태와 카탈로그

`-screen <case> -state <상태>`(Debug 빌드만): 같은 화면을 다른 가짜 데이터로 연다(되짚어 보기의 섞인 사진, 빈 서재, 알림창, 띠). `-state`가 없으면 기본(`standard`). 상태 목록은 `Chaekmeokja/DebugOnly/ScreenState.swift`, 화면과 상태 짝은 `ScreenCatalog.entries`.

| 무엇 | 명령 |
| --- | --- |
| 상태 열기 | `xcrun simctl launch --terminate-running-process '<시뮬레이터>' com.chaekmeokja.app.dev -screen review -state lowOcr` |
| 앱 안 카탈로그 | `... -screen catalog`. 묶음별 목록에서 줄을 누르면 그 상태의 진짜 화면이 열리고, 왼쪽 가운데 "목록"으로 돌아온다 |
| 카탈로그에서 바로 열기 | `... -screen catalog -catalogOpen review.lowOcr` (줄 id는 `<screen>.<state>`) |
| 스크린샷 갤러리 | `scripts/screen-gallery.sh '<시뮬레이터>' build/gallery`. 상태마다 라이트·다크·가장 큰 글자를 찍어 `build/gallery/index.html` 한 장. 끝나면 시뮬레이터 모드를 찍기 전 값으로 되돌린다. `ONLY='review'`, `MODES='light'`로 거른다 |

- 갤러리와 카탈로그 확인은 공용 "iPhone 17" 대신 전용 시뮬레이터(`xcrun simctl create 'iPhone 17 <이름>' com.apple.CoreSimulator.SimDeviceType.iPhone-17`)에 Debug 앱을 깔아 한다. 갤러리 스크립트가 화면 모드를 바꾼다.
- 갤러리는 CI에서 돌리지 않는다. 사람이 필요할 때 돌리고, 아티팩트로 올려 폰에서 본다.
## 새 상태를 더하는 법

1. `ScreenState`에 case 하나(주석에 무엇이 보이는지).
2. 가짜가 필요하면 `DebugOnly/Fakes/ScreenStateFakes.swift`에. `ScreenLaunch.makeAppModel`에서 상태로 가짜를 고르고, 화면 안 동작(띠, 안내)이 필요하면 `ScreenLaunch.openState()`에서 한다.
3. `ScreenCatalog.entries`에 줄 하나(묶음, 화면 문구 제목, screen, state). `ScreenCatalogTests`가 빠진 `Screen` case와 상태를 잡는다.
4. 열었을 때 그 상태가 보이는지 화면 모델 값으로 보는 테스트(`ScreenStateTests`).

## PR에 전후 화면 달기

iOS 화면의 모양이나 움직임이 바뀌는 PR이면 전과 후를 PR 댓글 하나로 단다. 보이는 것이 그대로면 달지 않고 PR 본문 Testing에 "보이는 변화 없음"이라고 적는다.

1. PR은 초안으로 연다. ready면 `pr-check`가 사람이 화면을 보기 전에 머지할 수 있다.
2. 전은 `origin/main`, 후는 PR의 최신 커밋을 빌드해 전용 시뮬레이터에서 같은 `-screen`·`-state`로 연다. 새 화면이면 후만 찍는다.
3. 모양이 바뀌면 전후를 나란히 붙인 그림(라이트·다크), 움직임이 바뀌면 전후를 나란히 붙인 GIF(5MB 이하)를 만든다. 느리게 만들었으면 몇 배인지 적는다. 버튼 동작을 바꿨으면 직접 눌러 본다.
4. 저장소가 공개다. `-screen`의 가짜 데이터 화면만 쓰고, 올리기 전에 그림과 GIF 프레임을 직접 본다. 사용자 사진, 개인 정보, 데스크톱이 보이면 쓰지 않는다.
5. 그림은 `pr-media/<PR 번호>` 브랜치(`git switch --orphan`으로 만들어 그림만 담는다)에 올리고, 커밋 SHA가 든 `raw.githubusercontent.com` 주소로 댓글에 건다. PR 브랜치에는 넣지 않는다.
6. 댓글에는 화면마다 무엇이 달라졌는지 한 줄, 그림, 못 찍거나 못 눌러 본 것을 적는다. 화면이 또 바뀌면 새로 달지 않고 그 댓글을 고친다. 댓글을 단 뒤 ready로 바꾼다.
7. PR이 머지되거나 닫히면 그 `pr-media/<PR 번호>` 브랜치와 내 컴퓨터에 남은 그림을 지운다. 그 전에는 지우지 않는다. 댓글은 그림 주소만 담아서, 지우면 그림이 안 보일 수 있다. 새 그림을 올릴 때 `git ls-remote --heads origin 'pr-media/*'`로 이미 닫힌 PR의 것이 남았는지 보고 함께 지운다.

찍지 못하면 PR 본문 Not tested에 "전후 화면 못 찍음"과 이유를 적고 초안으로 둔다.

## 서버와 워커

- 로컬 DB·저장소·서버·워커를 띄우는 순서는 `/device` 스킬의 앞 단계와 같다. 실기기가 없어도 서버까지만 띄워 쓴다.
- 서버: 바꾼 엔드포인트에 `curl`로 요청을 보내 상태 코드와 응답 본문을 본다. 남의 데이터 요청(404)과 인증 없는 요청(401)도 한 번씩 보낸다.
- 워커: 시험 사진으로 작업을 한 번 돌려 `ready` 또는 실패 코드까지 가는지 본다.
- 응답과 로그를 답에 옮길 때 문장 본문, 토큰, 이메일은 뺀다.

## 답하는 꼴

- 무엇을 열었는지(화면 case와 상태, 또는 요청), 무엇이 보였는지, 스크린샷 경로.
- 띄우지 못했으면 못 띄웠다고 말하고 이유를 적는다.
