# 디자인

iOS 앱을 만들 때 볼 디자인 자료다. claude.ai에 있는 시안과 디자인 시스템을 2026-10-30에 이 폴더로 옮겼다. Claude Code는 claude.ai 링크를 열 수 없으니, **iOS 작업은 이 폴더를 기준으로 한다.**

| 파일 | 내용 |
| --- | --- |
| [`design-system.md`](design-system.md) | 원칙, 색·글자·간격, Liquid Glass 쓰는 법, 말투와 화면 표기 규칙, 컴포넌트 7종(SwiftUI 대응 포함) |
| [`tokens.json`](tokens.json) | 색(라이트·다크·대비 증가 4테마), 글자 스타일, 간격, 모서리 값 |
| `screens/` | 화면 시안 19장(PNG 2배, HTML 원본). 화면 ID·상태별 시안 지도는 [`../common/screens.md`](../common/screens.md) |

## 원칙

- **모양은 시안, 동작은 기능 명세.** 둘이 다르면 기능 명세(그 기능의 최신 `work/<날짜>-<이름>/spec.md`)를 따르고, 시안을 고친다.
- 시안은 한 상태만 그렸다. 빈 상태·로딩·에러는 기능 명세의 완료 기준과 컴포넌트로 만든다.
- 색 값은 시안용 참고값이다. 코드에서는 `design-system.md`의 SwiftUI 시스템 색과 AccentColor를 쓴다.
- 화면 문구는 `design-system.md` "말투"와 "화면 표기"(중앙점 쓰지 않기)를 따른다.

## 바꿀 때

1. **이 폴더의 시안 파일이 기준이다**(2026-10-30). claude.ai의 원본 시안은 기록으로만 남고 따로 맞추지 않는다.
2. 시안을 바꾸면 HTML을 고치고 PNG를 다시 찍는다(390×844pt, 2배).
3. 바뀐 규칙은 `design-system.md`에 적는다. 동작이 바뀌면 기능 명세도 같은 커밋에 고친다.

## 원본 링크 (claude.ai, 비공개)

- [화면 시안](https://claude.ai/artifact/WGA57qH2KkUeenfHqFR1Y2)
- [디자인 시스템](https://claude.ai/artifact/DPMLTmthWJxxeQHC8McT7X)
- [화면 흐름 애니메이션](https://claude.ai/artifact/GuCTGkVmXpNDTkU5e1ZnFG)
