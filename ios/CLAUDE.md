# ios/CLAUDE.md — SwiftUI 앱

루트 `CLAUDE.md`에 더해, `ios/`에서 일할 때 지키는 규칙입니다. 아직 코드가 없습니다. 단계와 범위는 [`docs/dev/ios-plan.md`](../docs/dev/ios-plan.md).

## 볼 문서

| 무엇 | 문서 |
| --- | --- |
| 화면 목록, 탭 구성, 화면별 API, 상태별 시안 | `docs/product/screens.md` |
| 화면 동작(완료 기준) | `docs/product/features/<기능>.md` |
| 색·글자·간격·컴포넌트, 말투, 화면 표기 | `docs/design/design-system.md`, `docs/design/tokens.json` |
| 시안 이미지와 정확한 값 | `docs/design/screens/*.png`, 같은 이름의 `.html` |
| 주고받는 데이터 | `docs/dev/api/<기능>.md`, `docs/dev/api/conventions.md` |

## 화면 만들기

- **모양은 시안, 동작은 기능 명세.** 둘이 다르면 기능 명세를 따르고, 시안을 고치자고 알린다.
- 시안은 한 상태만 그렸다. 빈 상태·로딩·에러는 기능 명세의 완료 기준 문구와 컴포넌트로 만든다.
- 화면보다 컴포넌트(`design-system.md` "컴포넌트")를 먼저 만들고 화면에서 쓴다.
- 시스템 글꼴, 시스템 시맨틱 색, SF Symbols, 표준 탭 바·내비게이션·시트를 쓴다. 시안의 색 값을 하드코딩하지 않는다. 강조색은 AccentColor.
- 화면 문구는 `design-system.md` "말투"와 "화면 표기"(중앙점 쓰지 않기)를 따른다. 화면에서는 "해보기", 코드에서는 `action`.
- 라이트·다크·대비 증가, 큰 글자 크기에서 깨지지 않게 만든다(`design-system.md` "확인 체크리스트").

## 앱이 책임지는 것

서버가 검사하지 않고 앱만 지키는 규칙이 있다. 놓치면 데이터를 잃는다.

- 정책 숫자는 `GET /app-config`에서 받고 캐시한다. 앱 버전이 최소 지원 버전보다 낮으면 업데이트 화면(S19)만 보여 준다(S19는 1차 범위 밖이라 그 뒤에, 결정 D22).
- 사진 전처리: HEIC → JPEG, 긴 변 2048px, 페이지 영역 보정, 흐림 점수(`docs/dev/api/session-capture.md`).
- 사진은 앱 전용 폴더에 저장하고 사진 앱에는 저장하지 않는다(P-CAP-05, P-CAP-06).
- 업로드는 백그라운드로, 실패하면 기기에 남겨 다시 올린다. 사진마다 `Idempotency-Key`를 만들어 둔다(CAP-04, CAP-05, P-CAP-03).
- 안 올라간 사진이 있으면 되짚어 보기 "마치기"와 로그아웃을 막는다(REV-15, SET-04).
- 사진 썸네일은 앱이 만든다. 기기에 있는 사진을 줄여 쓰고, 없으면 `GET /photos/{photoId}/image`로 원본을 받아 줄여 캐시한다. 서버는 썸네일을 만들지 않는다(결정 D11).

## 정한 것

- 최소 iOS 26. `if #available` 분기를 만들지 않는다(ADR 0019).
- 화면마다 `@Observable` 화면 모델. 화면 모델은 `APIClient`를 프로토콜로 받아, 가짜 구현으로 미리 보기와 테스트를 한다. TCA 같은 구조 라이브러리는 쓰지 않는다(ADR 0020).
- Xcode 기본 `.xcodeproj` + 로컬 패키지 `DesignSystem`, `APIClient`. 화면은 색·글자·간격을 직접 쓰지 않고 `DesignSystem`의 토큰과 컴포넌트만 쓴다. DTO와 에러 코드는 `APIClient`에만 두고 `docs/dev/api/`와 1:1로 맞춘다(ADR 0021).
- 업로드 큐(오프라인 보관, 재시도, 이어 올리기)는 사람이 설계하는 영역이다. 설계 질문과 선택지를 먼저 보여 주고 승인 없이 구현하지 않는다(D31).
- API 클라이언트는 `URLSession`과 `Codable`로 손으로 쓴다. 코드 생성 도구는 쓰지 않고, `docs/dev/api/`에 JSON 예시가 있으면 그 예시를 DTO로 디코딩하는 테스트를 둔다(ADR 0022).
- 포맷은 swift-format(`swift format`, Xcode 툴체인에 들어 있음). SwiftLint·SwiftFormat은 쓰지 않는다(D35).
- 테스트는 Swift Testing. 백엔드처럼 이름에 기능 ID를 넣는다. 예: `@Test("REV-04 2문장 묶음 나누기는 두 행으로 갈라진다")`.

## 빌드

- 빌드와 실행은 Mac의 Xcode에서만 된다. Linux 클라우드 세션에서는 코드를 고칠 수만 있고 빌드는 확인할 수 없다. 그럴 때는 빌드를 확인하지 못했다고 말한다.

## 아직 정하지 않은 것

- 화면끼리 공유하는 상태(로그인, 업로드 큐)를 어디에 둘지(ADR 0020 "대가"). 그 화면을 만들 때 정한다.
- 업로드 큐 설계(D31). I4를 시작하기 전에 설계 질문과 선택지를 먼저 보여 준다.

위에 없는 결정(새 라이브러리 등)이 필요해도 먼저 묻는다.
