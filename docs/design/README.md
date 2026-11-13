# 디자인

iOS 앱을 만들 때 볼 디자인 자료다. **화면 시안의 기준은 claude.ai 캔버스의 "작업 중" 페이지다**(2026-11-08, SEO-29). 색·글자·컴포넌트 규칙은 이 폴더가 기준이다.

| 무엇 | 어디 |
| --- | --- |
| 화면 시안 | [캔버스](https://claude.ai/artifact/WGA57qH2KkUeenfHqFR1Y2) "작업 중" 페이지. 보드 이름은 `v2-<화면>.dc.html`, 화면 ID와 보드 지도는 [`../common/screens.md`](../common/screens.md) |
| 원칙, 색·글자·간격, 말투, 화면 표기, 컴포넌트 7종 | [`design-system.md`](design-system.md) |
| 색·글자·간격·모서리 값 | [`tokens.json`](tokens.json) |

캔버스의 "기존 시안" 페이지는 2026-10-30에 옮긴 19장의 기록이다. 고치지 않는다. 옛 PNG는 git 기록에 있다.

## 원칙

- **모양은 시안, 동작은 기능 명세.** 둘이 다르면 기능 명세(그 기능의 가장 최근 작업 폴더)를 따르고, 시안을 고친다.
- 시안에 없는 빈 상태·로딩·에러는 기능 명세의 완료 기준과 컴포넌트로 만든다.
- 시안의 색 값은 참고값이다. 코드에서는 `design-system.md`의 SwiftUI 시스템 색과 AccentColor를 쓴다. 캔버스 안의 토큰은 그리기용 사본이고, 어긋나면 `tokens.json`이 맞다.
- 화면 문구는 `design-system.md` "말투"와 "화면 표기"(중앙점 쓰지 않기)를 따른다.

## 읽는 법

- 캔버스는 Artifact 도구가 있는 Claude Code 세션(데스크톱 앱)에서 `read`로 읽는다. 보드 HTML에 정확한 값이 있다.
- iOS 작업 폴더 spec의 `screens:` 줄에 따른 보드 이름과 캔버스 버전을 적는다. 구현은 그 버전을 본다(`.claude/skills/design/SKILL.md`).

## 바꿀 때

1. 시안은 캔버스 "작업 중" 페이지에서 고친다. 저장소에는 시안 파일을 두지 않는다.
2. 새 보드를 더하거나 이름을 바꾸면 `../common/screens.md`의 시안 지도를 고친다.
3. 바뀐 규칙은 `design-system.md`에, 값은 `tokens.json`에 적는다. 동작이 바뀌면 `/design`으로 새 작업 폴더를 만든다.

## 다른 claude.ai 자료 (비공개)

- [디자인 시스템](https://claude.ai/artifact/DPMLTmthWJxxeQHC8McT7X): 기록용. 기준은 `design-system.md`
- [화면 흐름 애니메이션](https://claude.ai/artifact/GuCTGkVmXpNDTkU5e1ZnFG)
- [앱 아이콘 시안](https://claude.ai/artifact/D8xhC5Csaty6W1ZKLEMyxU): 1차 7안과 A·G 2차 변형(고른 안 A2), Icon Composer로 다듬은 1~4단계(2026-11-13, 초록 바탕에 크림 책 1.15배), 로그인 로고 전후
