# ios/CLAUDE.md — SwiftUI 앱

루트 `CLAUDE.md`에 더해, `ios/`에서 일할 때 지키는 규칙입니다. 아직 코드가 없습니다.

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

- 정책 숫자는 `GET /app-config`에서 받고 캐시한다. 앱 버전이 최소 지원 버전보다 낮으면 업데이트 화면(S19)만 보여 준다.
- 사진 전처리: HEIC → JPEG, 긴 변 2048px, 페이지 영역 보정, 흐림 점수(`docs/dev/api/session-capture.md`).
- 사진은 앱 전용 폴더에 저장하고 사진 앱에는 저장하지 않는다(P-CAP-05, P-CAP-06).
- 업로드는 백그라운드로, 실패하면 기기에 남겨 다시 올린다. 사진마다 `Idempotency-Key`를 만들어 둔다(CAP-04, CAP-05, P-CAP-03).
- 안 올라간 사진이 있으면 되짚어 보기 "마치기"와 로그아웃을 막는다(REV-15, SET-04).
- 사진 썸네일은 앱이 만든다. 기기에 있는 사진을 줄여 쓰고, 없으면 `GET /photos/{photoId}/image`로 원본을 받아 줄여 캐시한다. 서버는 썸네일을 만들지 않는다(결정 D11).

## 빌드

- 빌드와 실행은 Mac의 Xcode에서만 된다. Linux 클라우드 세션에서는 코드를 고칠 수만 있고 빌드는 확인할 수 없다. 그럴 때는 빌드를 확인하지 못했다고 말한다.

## 아직 정하지 않은 것

iOS 쪽 미정 항목(최소 iOS 버전, 프로젝트 관리 방식, API 클라이언트, 포맷 도구)은 [`docs/open-questions.md`](../docs/open-questions.md) "개발"에 있다. 정하기 전에 쓰게 되면 먼저 묻는다.
