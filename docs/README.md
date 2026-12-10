# 책먹자 문서

이 폴더에는 설계 결정만 둡니다.

| 폴더 | 무엇 |
| --- | --- |
| `decisions/` | 대안을 비교해 고른 설계 결정(ADR). 한 결정당 한 파일. 목록은 `decisions/README.md` |

처리방침·약관·지원 페이지 원본은 저장소 루트 `site/`(정적 HTML, chaekmeokja.jeongseonghun.com)에 있습니다.

그 밖의 것(GitHub Issues, `server/openapi.yaml`, `.claude/rules/`, `CONTRIBUTING.md`, `ops/README.md`)이 어디 있는지는 `.claude/rules/docs.md` "한 사실은 한 곳에" 표가 기준입니다. 구성도는 루트 `README.md` "구성".

우선순위: 코드 > 정한 Done when(PR 본문·이슈) > 나머지 문서. 어긋나면 사람과 일할 때는 멈추고 묻고, `/work`에서는 받은 할 일에 가장 가깝게 정해 PR 본문에 적는다(루트 `CLAUDE.md` "멈추고 물어볼 때").

## 시각 자료 (claude.ai 아티팩트)

저장소에 넣지 않고 claude.ai에 둔 기록용 자료입니다. 링크는 비공개라 본인 계정에서만 열립니다.

| 자료 | 내용 | 링크 |
| --- | --- | --- |
| 디자인 시스템 | 기록용. 기준은 iOS `DesignSystem` 패키지 | https://claude.ai/artifact/DPMLTmthWJxxeQHC8McT7X |
| 화면 시안 | 기록용. 기준은 앱 코드 | https://claude.ai/artifact/WGA57qH2KkUeenfHqFR1Y2 |
| 화면 흐름 애니메이션 | 16장면, 먹는다·소화한다·영양이 된다 | https://claude.ai/artifact/GuCTGkVmXpNDTkU5e1ZnFG |
| 백엔드 아키텍처 | 구성 요소와 업로드·복습 흐름 애니메이션 | https://claude.ai/artifact/Mp2Q5ZPs2xFQ3WgUBJykEH |
| 15초 소개 영상 | 앱 소개 애니메이션 | https://claude.ai/artifact/6juALdt3CUZy7JuMaom1qh |

원본 기획 문서(기록용, 더 이상 고치지 않음): [컨셉·화면 목록](https://claude.ai/artifact/2Hp9VucHAFE4w6tFYVsUJe) · [기능 명세와 정책](https://claude.ai/artifact/G3FdUWEMdkkdhrdHsZfZH5) · [API 명세](https://claude.ai/artifact/QtYTTZMHGKahVyXyKgh2Et) · [성공 지표](https://claude.ai/artifact/TSTSLhtK55se6NddU5uuY1) · [백엔드 계획·ERD](https://claude.ai/artifact/5xzDtRxkdvgdv8eoQx527k)

캔버스는 Artifact 도구가 있는 Claude Code 세션(데스크톱 앱)에서 읽습니다.
