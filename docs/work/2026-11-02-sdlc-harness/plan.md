# Plan: 작업 폴더 흐름

intent: [intent.md](intent.md) · spec: [spec.md](spec.md) (WF-01~WF-10)

이 plan이 머지되면 같은 접두어 `work/2026-11-02-sdlc-harness/`로 아래 층을 쌓는다. 모든 층이 기준 파일을 바꾸므로 예상 라벨은 전부 `위험:관문`이고, 사람이 코드 전부를 읽는다.

## 층과 바꿀 파일

| 순서 | 층 | 한 문장 | 바꿀 파일 | 요구사항 |
| --- | --- | --- | --- | --- |
| 1 | `adr` | 결정과 규칙, 템플릿을 먼저 둔다 | `docs/dev/decisions/0024-work-folders.md`(새로), `docs/dev/decisions/README.md`(0024 추가, 0017 대체됨), `docs/dev/decisions/0017-…md`(상태만), `docs/work/README.md`(새로: 규칙, 기능 ID 읽는 법), `docs/work/_template/{intent,spec,plan}.md`(새로) | WF-01, 02 |
| 2 | `common` | 공통 지침을 한 곳으로 옮긴다(내용 불변) | `git mv`: `dev/api/conventions.md`, `dev/data-model.md`, `dev/architecture.md`, `product/screens.md`, `dev/events.md` → `docs/common/`. 이 다섯 파일을 가리키는 링크 | WF-08 |
| 3 | `migrate` | 기획 8개를 첫 작업 폴더로 옮긴다(내용 불변) | `docs/work/2026-10-30-<기능>/{intent,spec,plan}.md` ×8. `spec.md` = 기능 문서(요구사항 절) + API 문서(설계 절). auth, settings의 `plan.md` = `acceptance/<기능>/REVIEW.md`. 삭제: `docs/product/features/`, `docs/dev/api/<기능>.md` ×8, `acceptance/{auth,settings}/REVIEW.md`. 링크 | WF-09 |
| 4 | `ci` | 단계 사이 기계 검사를 들인다 | `.github/scripts/work-index.py`·시험(새로), `.github/scripts/plan-check.py`·시험(`review-sheet-check.py` 대체), `.github/scripts/acceptance-lock.sh`(새 파일 추가 허용, 라벨 처리 삭제), `.github/scripts/gate-check.sh`·시험(새 인수 테스트 파일 제외), `.github/gate-paths.txt`, `.github/workflows/server-ci.yml`(잡: `work-index`, `plan-first` 새로, `review-sheet`는 이름 그대로 `plan-check`를 돌림) | WF-04, 05, 06, 07 |
| 5 | `skills` | 도구를 새 흐름에 맞춘다 | `.claude/skills/work/SKILL.md`(새로), `.claude/skills/build-stage/SKILL.md`, `.claude/skills/pr/SKILL.md`, `.claude/skills/decide/SKILL.md`, `.claude/skills/doc-check/SKILL.md`, `.claude/agents/{spec-auditor,reviewer,doc-auditor}.md`, `.claude/hooks/protect-files.sh`·시험, 삭제: `.claude/skills/{spec-tests,api-change}/` | WF-03, 10 |
| 6 | `docs` | 지도와 규칙 문장을 맞춘다 | 루트 `CLAUDE.md`(문서 표, 작업 도구 표), `docs/CLAUDE.md`(한 사실은 한 곳에 표), `docs/README.md`(지도), `docs/dev/git.md`(브랜치 이름, 작업 흐름 절, 인수 테스트 부분), `docs/dev/roadmap.md`(구현하는 방법) | WF-01, 02, 07 |

## 순서의 이유

- 결정(1)을 먼저 둬야 나머지 층이 그 결정을 가리킬 수 있다.
- 옮기기(2, 3)를 검사(4)보다 먼저 한다. `plan-check`와 `work-index`가 새 경로를 읽기 때문이다.
- 색인(4)을 스킬(5)보다 먼저 한다. 색인 없이 스킬을 바꾸면 AI가 최신 spec을 못 찾는다(spec 우려 3).
- 옮기기 층에서는 내용을 한 글자도 바꾸지 않는다. 고칠 문장이 보이면 이 작업이 끝난 뒤 새 작업 폴더로 한다.

## 위험

| 위험 | 대응 |
| --- | --- |
| 이전 diff가 수천 줄이다(spec 우려 2) | 3층 PR에 "내용 불변" 확인 결과를 붙인다(아래 증명 WF-09). 사람은 확인 결과와 폴더 구조만 본다 |
| `review-sheet`는 브랜치 보호의 필수 검사 이름이다 | 잡 이름은 그대로 두고 안에서 `plan-check`를 돌린다. 새 잡 `work-index`, `plan-first`는 머지 뒤 사람이 필수 검사에 더한다 |
| `acceptance-lock` 완화가 잠금을 약하게 할 수 있다 | 시험으로 "머지된 테스트 수정·삭제는 실패"가 그대로인지 증명한다 |
| 옛 경로 링크가 남는다 | 층 2, 3, 6에서 옛 경로 `grep`이 0건인지 확인한다 |
| 열린 PR과 부딪힌다(spec 우려 1) | 받아들인다. 옮기지 않는다 |
| 이 작업은 새 검사 없이 돈다(spec 우려 5) | 층마다 사람이 순서를 지키고, 4층이 머지된 뒤부터 검사가 이 스택 위 층에도 걸린다 |

## 증명

| ID | 상황 → 기대 | 확인 방법 |
| --- | --- | --- |
| WF-01 | 템플릿 셋과 규칙이 있다. 이 폴더가 첫 예시다 | `docs/work/_template/` 세 파일, `docs/work/README.md` |
| WF-02 | 이 스택의 intent → spec → plan 머지가 곧 승인이다 | 이 작업 자체. `git.md` 작업 흐름 절 |
| WF-03 | `main`에 있는 폴더의 `intent.md`를 편집 → 훅이 막음(exit 2). 같은 폴더 브랜치에서 `plan.md` 편집 → 허용. 다른 브랜치에서 그 `plan.md` 편집 → 막음. 아직 `main`에 없는 새 폴더 → 허용 | `protect-files` 시험 스크립트(경우 넷) |
| WF-04 | `plan.md`가 `main`에 없는 폴더 브랜치가 `server/`를 바꿈 → 실패. 있으면 → 통과. `work/` 브랜치가 아니면 → 해당 없음. `docs/`만 바꾸면 → 통과 | `plan-first` 시험(경우 넷) |
| WF-05 | 정상 선언 → 색인 생성. 같은 ID를 두 폴더가 "새로" → 실패. 결번 ID 재사용 → 실패. "바꿈" → 늦은 폴더가 최신 | `work-index` 시험(경우 넷). 이전한 8개 폴더로 색인이 만들어짐 |
| WF-06 | 증명에 spec 범위 ID가 빠짐 → 실패. 없는 테스트 클래스 → 실패. `conventions.md`에 없는 에러 코드 → 실패. 이전한 auth, settings → 통과 | `plan-check` 시험(경우 넷) |
| WF-07 | 새 인수 테스트 파일 추가 → 라벨 없이 통과, `gate-check` 관문 아님. 머지된 테스트 내용 변경 → 실패. `@Tag("pending")` 줄 삭제 → 통과. `support/` 변경 → 관문 | `acceptance-lock` 시험, `gate-check.test.sh`(경우 추가) |
| WF-08 | 공통 문서 다섯 개가 `docs/common/`에 있고, 옛 경로를 가리키는 곳이 없다 | `git grep` 옛 경로 0건 |
| WF-09 | 옛 기능 문서와 API 문서 16개의 모든 줄이 새 `spec.md`에 같은 순서로 있다. 옛 `REVIEW.md` 두 개의 모든 줄이 새 `plan.md`에 있다 | 내용 불변 확인 스크립트 결과를 3층 PR에 붙임. `./gradlew test` 통과 |
| WF-10 | 스킬과 에이전트가 새 경로만 가리킨다. 지운 스킬을 가리키는 곳이 없다 | `git grep` 옛 경로·지운 스킬 이름 0건, `/doc-check` 실행 결과 |

모든 층 공통: `cd server && ./gradlew test` 통과, `bash .github/scripts/gate-check.test.sh` 통과, 각 층 PR의 CI 초록.

## 머지 뒤 사람이 할 일

- 브랜치 보호 필수 검사에 `work-index`, `plan-first` 추가
- `tests-approved` 라벨 삭제
