# 책먹자 문서

기획 단계에서 Claude Docs로 만든 문서를 내보내 기능별로 나눈 것입니다(2026-10-24 기준).

> **이 폴더가 기준 문서입니다.** claude.ai의 Claude Docs 문서는 기획 기록으로만 남기고 따로 고치지 않습니다.

동작을 바꾸는 일은 작업 폴더의 **intent → spec → plan**으로 시작합니다([`work/README.md`](work/README.md)). 여러 기능이 같이 쓰는 지침은 `common/`에 둡니다.

```
docs/
├── product/                 제품 전체의 의도 (모든 작업 intent의 기준선)
│   ├── concept.md           컨셉, 타깃, 차별점, MVP 범위, 톤
│   └── metrics.md           성공 지표, 검증할 가설
├── work/                    작업 폴더
│   ├── README.md            폴더 규칙, 기능 ID 읽는 법
│   ├── 2026-10-30-<기능>/   옛 형식의 MVP 기획. 기능마다 /design으로 새 폴더로 옮기는 중(목록은 work/README.md)
│   └── <날짜>-<도메인>-<이름>/  intent.md(무엇을, 왜)  spec.md(어떻게)  plan.md(구현 단위)  report.md(정한 것, 못 한 것)
├── common/                  여러 기능이 같이 쓰는 지침. 고쳐 쓴다
│   ├── conventions.md       공통 API 규칙, 엔드포인트 표, 상태 값, 에러 코드, 앱 설정
│   ├── data-model.md        ERD
│   ├── architecture.md      구성도, 모듈 경계, 작업 처리 정책(P-JOB)
│   ├── screens.md           화면 목록(S01~S19), 탭 구성, 화면별 API와 시안
│   └── events.md            이벤트 정의와 수집 API
├── legal/                   사이트(jeongseonghun.com/chaekmeokja)에 올리는 처리방침·약관·지원 페이지 원본. 사이트에는 복사본
├── dev/                     작업 방식
│   ├── decisions/           설계 결정 기록(ADR), 한 결정당 한 파일
│   ├── git.md               브랜치·커밋·PR 규칙
│   ├── ops.md               운영 절차: 맥북·Lightsail 띄우기, Cloudflare(DNS·R2·Tunnel), 옮기기
│   ├── risk.md              위험한 곳 표(설계와 리뷰 때 본다)
│   ├── testing.md           테스트 쓰기·고치기·기계 검사·함정
│   ├── lessons.md           찾은 문제 수집함
│   ├── roadmap.md           개발 순서와 상태
│   ├── experiments.md       OCR·검출 실험 기록
│   ├── qa/                  앱을 돌려 본 QA 기록, 고친 것의 AS-IS·TO-BE
│   └── ideas.md             작업 방식 아이디어 중 나중에 할 것
├── design/                  디자인 시스템(말투·화면 표기 포함), 토큰. 화면 시안은 claude.ai 캔버스(design/README.md)
└── open-questions.md        아직 정하지 않은 것 (MVP 동안. 새 질문은 각 작업의 intent로)
```

| 언제 | 볼 문서 |
| --- | --- |
| 기능을 구현·테스트할 때 | 그 기능의 `work/<폴더>/intent.md`(완료 기준) + `spec.md` + `plan.md` + `common/conventions.md` |
| 테이블을 만들 때 | `common/data-model.md` |
| 구조·기술 선택이 궁금할 때 | `common/architecture.md`, `dev/decisions/` |
| 방향이 헷갈릴 때 | `product/concept.md` |
| 화면(iOS)을 만들 때 | `common/screens.md` → 캔버스 보드 + 그 기능의 최신 `spec.md` + `design/design-system.md` |

우선순위: spec(요구사항과 API 설계) > 데이터 모델 > 나머지. 어긋나면 사람과 일할 때는 멈추고 묻고, 작업 폴더 흐름에서는 가정해 spec이나 report.md에 적는다(루트 `CLAUDE.md` "멈추고 물어볼 때").

## 시각 자료 (claude.ai 아티팩트)

저장소에 넣지 않고 claude.ai에 둔 자료입니다. 화면 시안은 캔버스가 기준이고(`design/README.md`), 나머지는 기록용입니다. 링크는 비공개라 본인 계정에서만 열립니다.

| 자료 | 내용 | 링크 |
| --- | --- | --- |
| 디자인 시스템 | 기록용. 기준은 `design/design-system.md`, `design/tokens.json` | https://claude.ai/artifact/DPMLTmthWJxxeQHC8McT7X |
| 화면 시안 (기준) | "작업 중" 페이지가 화면 시안의 기준. 보드 지도는 `common/screens.md` "시안" | https://claude.ai/artifact/WGA57qH2KkUeenfHqFR1Y2 |
| 화면 흐름 애니메이션 | 16장면, 먹는다·소화한다·영양이 된다 | https://claude.ai/artifact/GuCTGkVmXpNDTkU5e1ZnFG |
| 백엔드 아키텍처 | 구성 요소와 업로드·복습 흐름 애니메이션 | https://claude.ai/artifact/Mp2Q5ZPs2xFQ3WgUBJykEH |
| 15초 소개 영상 | 앱 소개 애니메이션 | https://claude.ai/artifact/6juALdt3CUZy7JuMaom1qh |

원본 기획 문서(기록용, 더 이상 고치지 않음): [컨셉·화면 목록](https://claude.ai/artifact/2Hp9VucHAFE4w6tFYVsUJe) · [기능 명세와 정책](https://claude.ai/artifact/G3FdUWEMdkkdhrdHsZfZH5) · [API 명세](https://claude.ai/artifact/QtYTTZMHGKahVyXyKgh2Et) · [성공 지표](https://claude.ai/artifact/TSTSLhtK55se6NddU5uuY1) · [백엔드 계획·ERD](https://claude.ai/artifact/5xzDtRxkdvgdv8eoQx527k)

캔버스는 Artifact 도구가 있는 Claude Code 세션(데스크톱 앱)에서 읽습니다.
