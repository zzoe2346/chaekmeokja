# QA1: 시뮬레이터로 첫 화면 돌려 보기 (2026-11-10)

- Build: `main` 4a1144c, iPhone 17 시뮬레이터(iOS 26), Debug, 개발용 로그인
- Server: 이 Mac의 `bootRun`, 워커 없음, `ANTHROPIC_API_KEY` 없음
- Scope: 로그인, 서재, 책 상세, 책 추가, 독서 시작, 독서 중, 완료 요약, 내 문장, 해보기, 설정, 다크 모드
- Not covered: 촬영, 되짚어 보기, 해보기 제안(워커와 API 키 없음), 큰 글자, 오프라인. 시뮬레이터가 붙여넣기를 막아 글 입력이 필요한 흐름은 거의 못 봤다

## Findings

| ID | Screen | Severity | Status | PR |
| --- | --- | --- | --- | --- |
| QA1-01 | S03 책 고르기, S05 독서 중 | P0 | fixed | #253 |
| QA1-02 | S05 독서 중 | P0 | fixed | #253 |
| QA1-03 | S19 업데이트 필요 | P1 | fixed | #253 |
| QA1-04 | S12 책으로 보기 시트 | P1 | fixed | #253 (QA1-01로) |
| QA1-05 | S04 책 추가 | P1 | fixed | QA1-01 뒤. 시뮬레이터 확인 2026-11-14 |
| QA1-06 | S04 책 추가, S15 고치기 | P2 | fixed | #270. 시뮬레이터 확인 2026-11-14 |
| QA1-07 | S17 설정 | P2 | fixed | #254 |
| QA1-08 | S17 설정 | P2 | fixed | #254 |
| QA1-09 | S12 내 문장 | P2 | fixed | #253 |
| QA1-10 | S15 책 상세 | P2 | fixed | 빈 안내 한 줄, 이 PR |
| QA1-11 | S01 로그인 | P2 | fixed | #254 |
| QA1-12 | 탭 배경 | P2 | fixed | #254 |
| QA1-13 | 앱 아이콘 | P2 | fixed | #275, #335. 시뮬레이터 확인 2026-11-14 |

- QA1-05: 책 추가 시트에서 "추가"를 누르자 시트가 닫혔는데 책이 생기지 않았고 문구도 없었다. 내 탭이 잘못 들어갔을 수 있다. QA1-01을 고친 뒤 다시 본다.
- QA1-06: 제목 칸 안내가 "[책 제목]"(대괄호), 저자 칸은 "저자"라 맞지 않는다.
- QA1-10: 문장도 해보기도 없는 책은 표지 자리와 제목만 보이고 나머지가 비어 있다. 독서 기록, 문장, 해보기 칸과 빈 안내가 없다.

## QA1-01 책을 못 불러와 독서를 시작할 수 없음

- AS-IS: 독서 시작 → 책 고르기 시트에 "책을 불러오지 못했어요. 당겨서 다시 해 주세요"만 나온다. 열린 세션이 있으면 독서 중 화면에 타이머 없이 "잠시 뒤에 다시 해 주세요"가 나온다.
- TO-BE: 마지막으로 읽은 책과 읽는 중인 책이 나오고, 눌러서 시작하면 타이머가 돈다. 독서 끝 → 완료 요약까지 간다.
- Cause: 서버는 시각을 마이크로초까지 보낸다(`2026-11-10T11:38:31.393699Z`). 생성 클라이언트는 기본 날짜 변환(`.iso8601`)을 써서 소수 초를 읽지 못해 응답 전체가 실패했다. 원시 JSON으로 읽는 화면(서재 등)은 이미 소수 초를 읽어서 멀쩡했다. 테스트의 가짜 응답에는 소수 초가 없어 잡히지 않았다.
- Fix: `ios/Packages/APIClient/Sources/APIClient/ServerDateTranscoder.swift`(소수 초가 있어도 없어도 읽음)를 만들고 `APIService`의 두 `Client`에 `configuration: .server`로 넣었다. 영향: `BooksAPI`, `BookAddAPI`, `SessionsAPI`, `HighlightsAPI`·`ReviewAPI`의 생성 클라이언트 호출.
- Verify: `ServerDateDecodingTests`(실제 서버 응답 모양 3개), 시뮬레이터에서 책 고르기 → 독서 중 → 완료 요약.

| AS-IS | TO-BE |
| --- | --- |
| ![](img/2026-11-10/QA1-01-before.png) | ![](img/2026-11-10/QA1-01-after.png) ![](img/2026-11-10/QA1-01-after-reading.png) |

## QA1-02 독서 중 화면을 불러오지 못하면 나갈 길이 없음

- AS-IS: 세션을 불러오지 못하면 "찍기"(꺼짐)와 "다시 해 보기"만 있다. 이 화면은 "독서 끝" 말고 나가는 길이 없는데(SES-03) 그 버튼이 사라져 사용자가 갇힌다.
- TO-BE: "다시 해 보기" 아래에 "독서 끝"이 남는다. 세션 ID만으로 끝내므로 불러오지 못해도 끝낼 수 있다.
- Cause: 불러오기 실패 상태에서 주 버튼이 "다시 해 보기"로 바뀌고 끝내기 버튼이 없었다.
- Fix: `ios/Chaekmeokja/Features/Reading/ReadingView.swift`.
- Verify: 전체 iOS 테스트 통과. 실패 상태를 다시 만들 방법(서버를 끄기)이 없어 TO-BE 스크린샷은 없다.

| AS-IS | TO-BE |
| --- | --- |
| ![](img/2026-11-10/QA1-02-before.png) | 없음 |

## QA1-03 모든 사용자에게 업데이트 화면이 나옴

- AS-IS: 실기기에 설치하자 업데이트 필요 화면(S19)만 나왔다.
- TO-BE: 로그인 화면으로 간다.
- Cause: 앱 버전(`MARKETING_VERSION`) 0.1이 서버 최소 지원 버전 1.0.0보다 낮았다.
- Fix: `ios/Chaekmeokja.xcodeproj/project.pbxproj`의 `MARKETING_VERSION`을 1.0.0으로.
- Verify: 버전을 덮어쓰지 않고 빌드한 앱이 업데이트 화면 없이 서재로 들어감(시뮬레이터). 실기기는 다시 설치해 봐야 한다.

## QA1-04 내 문장 "책으로 보기" 시트에 책이 없음

- AS-IS: 책이 2권인데 "모든 책 0개"와 "최근 읽은 순" 머리글만 보이고 목록이 비었다.
- TO-BE: 책 목록이 나온다.
- Cause: QA1-01과 같다(`GET /books`). 실패하면 개수를 빼고 보이는 것은 원래 설계다(`MySentencesModel.loadBooks`).
- Fix: QA1-01.
- Verify: QA1-01의 테스트. 고친 뒤 이 시트를 시뮬레이터에서 다시 열어 보지는 않았다.

## QA1-09 내 문장 빈 상태 아래에 앞이 끊긴 구분선

- AS-IS: 남긴 문장이 없을 때 빈 상태 안내 아래에 왼쪽이 비어 있는 구분선 하나가 보인다.
- TO-BE: 구분선이 없다.
- Cause: 빈 상태(`ContentUnavailableView`)를 목록(`List`)의 한 줄로 넣어서, 줄 구분선이 글자 시작 위치부터 그려졌다.
- Fix: `ios/Chaekmeokja/Features/MySentences/MySentencesView.swift`에서 빈 상태 줄에 `.listRowSeparator(.hidden)`.
- Verify: 시뮬레이터 문장 탭(문장 0개).

| AS-IS | TO-BE |
| --- | --- |
| ![](img/2026-11-10/QA1-09-before.png) | ![](img/2026-11-10/QA1-09-after.png) |

## QA1-07 설정 머리글 모양이 섞임

- AS-IS: "도움말" 머리글만 굵은 검정이고 "복습 알림", "계정"은 회색이다.
- TO-BE: 세 머리글 모두 시스템 기본 모양이다.
- Cause: "도움말" 섹션 전체에 `.foregroundStyle(.primary)`가 붙어 머리글까지 물들었다.
- Fix: `ios/Chaekmeokja/Features/Settings/SettingsView.swift`에서 글자색을 줄에만 준다. QA2(HIG 검토)와 같은 PR.
- Verify: 시뮬레이터 설정.

| AS-IS | TO-BE |
| --- | --- |
| ![](img/2026-11-10/QA1-07-before.png) | ![](img/2026-11-10/QA1-07-after.png) |

## QA1-08 계정 삭제 칸 아래 모서리가 각짐

- AS-IS: "계정 삭제" 칸 아래 모서리가 각지고, 그 아래 반쪽 구분선이 남는다.
- TO-BE: 둥근 칸 하나이고, 버전은 그 아래 바닥글이다.
- Cause: 버전 글자를 같은 섹션의 투명한 줄로 넣어서, 칸이 두 줄로 나뉘었다.
- Fix: `SettingsView.swift`에서 버전을 섹션 바닥글로 옮겼다.
- Verify: 시뮬레이터 설정(QA1-07 스크린샷 아래쪽).

## QA1-11 로그인 버튼 정렬

- QA2-14(시스템 Apple 로그인 버튼, 화면 폭 채움)로 고쳤다. 로그인 화면 스크린샷은 없다.

## QA1-12 문장 탭만 흰 바탕

- AS-IS: 서재와 설정은 회색 바탕, 문장 탭은 흰 바탕이다.
- TO-BE: 문장 탭도 회색 바탕 그룹 목록이다.
- Cause: 문장 탭만 `.listStyle(.plain)`이었다. HIG Lists and tables: 자료에 맞는 목록 모양을 앱 안에서 맞춘다.
- Fix: `ios/Chaekmeokja/Features/MySentences/MySentencesView.swift`에서 `.plain`을 지우고 빈 상태 줄 바탕을 투명하게.
- Verify: 시뮬레이터 문장 탭.

| AS-IS | TO-BE |
| --- | --- |
| ![](img/2026-11-10/QA1-12-before.png) | ![](img/2026-11-10/QA1-12-after.png) |
