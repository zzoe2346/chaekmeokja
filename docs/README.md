# 책먹자 문서

기획 단계에서 Claude Docs로 만든 문서를 내보내 기능별로 나눈 것입니다(2026-10-24 기준).

> **이 폴더가 기준 문서입니다.** 명세를 바꿀 때는 이미 머지한 작업 폴더를 고치지 않고 새 작업 폴더를 만듭니다(ADR 0024). 여러 기능이 같이 쓰는 `common/`만 그 자리에서 고칩니다. claude.ai의 Claude Docs 문서는 기획 기록으로만 남기고 따로 고치지 않습니다.

동작을 바꾸는 일은 날짜 작업 폴더의 **intent → spec → plan**으로 시작하고, 폴더는 날짜순으로 쌓기만 합니다([ADR 0024](dev/decisions/0024-work-folders.md), [`work/README.md`](work/README.md)). 여러 기능이 같이 쓰는 지침만 `common/`에 두고 고쳐 씁니다.

```
docs/
├── product/                 제품 전체의 의도 (모든 작업 intent의 기준선)
│   ├── concept.md           컨셉, 타깃, 차별점, MVP 범위, 톤
│   └── metrics.md           성공 지표, 검증할 가설
├── work/                    작업 폴더. 쌓기만 한다
│   ├── README.md            규칙, 기능 ID 선언, 기능 ID 읽는 법
│   ├── _template/           intent.md (spec·plan은 템플릿 없이 필수 요소만)
│   ├── 2026-10-30-<기능>/   MVP 기획 8개 (auth, settings, library, session-capture, review, action, highlights, reminder)
│   └── <날짜>-<이름>/       intent.md(왜)  spec.md(요구사항과 API 설계)  plan.md(층과 증명)
├── common/                  여러 기능이 같이 쓰는 지침. 고쳐 쓴다
│   ├── conventions.md       공통 API 규칙, 엔드포인트 표, 상태 값, 에러 코드, 앱 설정
│   ├── data-model.md        ERD
│   ├── architecture.md      구성도, 모듈 경계, 작업 처리 정책(P-JOB)
│   ├── screens.md           화면 목록(S01~S19), 탭 구성, 화면별 API와 시안
│   └── events.md            이벤트 정의와 수집 API
├── dev/                     작업 방식
│   ├── decisions/           설계 결정 기록(ADR), 한 결정당 한 파일
│   ├── git.md               브랜치·커밋·PR·리뷰 규칙
│   ├── risk.md              리뷰 위험 라벨 기준
│   ├── roadmap.md           개발 순서, 진행 상황
│   └── experiments.md       OCR·검출 실험 기록
├── design/                  디자인 시스템(말투·화면 표기 포함), 토큰, 화면 시안 19장(PNG·HTML)
└── open-questions.md        아직 정하지 않은 것 (MVP 동안. 새 질문은 각 작업의 intent로)
```

| 언제 | 볼 문서 |
| --- | --- |
| 기능을 구현·테스트할 때 | 그 기능 ID의 최신 `work/<폴더>/spec.md`(`python3 .github/scripts/work-index.py . --id <ID>`) + `plan.md` + `common/conventions.md` |
| 테이블을 만들 때 | `common/data-model.md` |
| 구조·기술 선택이 궁금할 때 | `common/architecture.md`, `dev/decisions/` |
| 방향이 헷갈릴 때 | `product/concept.md` |
| 화면(iOS)을 만들 때 | `common/screens.md` → 시안 + 그 기능의 최신 `spec.md` + `design/design-system.md` |

우선순위: spec(요구사항과 API 설계) > 데이터 모델 > 나머지. 어긋나면 작업을 멈추고 사람에게 묻습니다.

## 시각 자료 (claude.ai 아티팩트)

저장소에 넣지 않고 claude.ai에 둔 자료입니다. 링크는 비공개라 본인 계정에서만 열립니다.

| 자료 | 내용 | 링크 |
| --- | --- | --- |
| 디자인 시스템 | 색·글자·간격 토큰, 컴포넌트, SwiftUI 대응 | https://claude.ai/artifact/DPMLTmthWJxxeQHC8McT7X |
| 화면 시안 | 화면 19개 (서재, 책 고르기, 첫 가입 약관, 독서 중, 촬영, 되짚어 보기 6종, 직접 입력, 해보기 제안·목록·상세, 문장 상세, AI로 고치기, 복습 카드, 업데이트 필요) | https://claude.ai/artifact/WGA57qH2KkUeenfHqFR1Y2 |
| 화면 흐름 애니메이션 | 16장면, 먹는다·소화한다·영양이 된다 | https://claude.ai/artifact/GuCTGkVmXpNDTkU5e1ZnFG |
| 백엔드 아키텍처 | 구성 요소와 업로드·복습 흐름 애니메이션 | https://claude.ai/artifact/Mp2Q5ZPs2xFQ3WgUBJykEH |
| 15초 소개 영상 | 앱 소개 애니메이션 | https://claude.ai/artifact/6juALdt3CUZy7JuMaom1qh |

원본 기획 문서(기록용, 더 이상 고치지 않음): [컨셉·화면 목록](https://claude.ai/artifact/2Hp9VucHAFE4w6tFYVsUJe) · [기능 명세와 정책](https://claude.ai/artifact/G3FdUWEMdkkdhrdHsZfZH5) · [API 명세](https://claude.ai/artifact/QtYTTZMHGKahVyXyKgh2Et) · [성공 지표](https://claude.ai/artifact/TSTSLhtK55se6NddU5uuY1) · [백엔드 계획·ERD](https://claude.ai/artifact/5xzDtRxkdvgdv8eoQx527k)

디자인 시스템과 화면 시안은 `docs/design/`으로 옮겼습니다(2026-10-30). Claude Code는 claude.ai 링크를 열 수 없으므로 iOS 작업은 그 폴더를 기준으로 합니다.
