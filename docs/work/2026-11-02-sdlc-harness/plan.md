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

## 계획에서 벗어난 것

빌드하면서 바뀐 것. 같은 브랜치에서 이 plan을 함께 고쳤다(WF-03).

1. **`tests-approved` 라벨을 남긴다(WF-07과 다름).** 새 인수 테스트 추가에는 라벨이 필요 없게 했지만, 머지된 인수 테스트를 고치거나 지우는 길이 라벨 말고는 없다. spec이 "바꿈"으로 완료 기준을 고치면 테스트도 고쳐야 하는데, 라벨을 없애면 그 PR이 영영 머지되지 않는다. 그래서 수정·삭제의 사람 승인 수단으로만 남긴다. 받아들이지 않으면 이 층에서 다른 길을 정해야 한다.
2. **`plan-check`는 정책 ID(P-)를 요구하지 않는다(WF-06보다 약함).** settings가 정한 P-DATA-02를 library 테스트가 확인하듯, 정책은 다른 기능의 증명에 있을 수 있다. 기능 ID(P- 아님)는 모두 요구한다.
3. **3층 순서를 바꿨다.** main의 검사 스크립트가 3층 PR을 판정하므로, `review-sheet-check.py`가 작업 폴더 spec도 읽게 하는 호환 코드를 2층에 먼저 넣었다. `REVIEW.md` 원본은 3층에서 복사만 하고, 새 잠금(4층)이 `main`에 들어간 뒤 판정되도록 6층에서 지웠다.
4. **6층 PR에는 `tests-approved` 라벨이 한 번 필요하다.** `REVIEW.md`를 지우는 것은 인수 테스트 폴더의 변경이라 잠금 위반이다. 새 잠금은 테스트 코드가 아닌 변경에 "pending은 모두 실패" 검사를 부르지 않는다(옛 잠금은 불러서, 이미 구현돼 통과하는 pending 테스트 때문에 실패했다).

5. **리뷰를 받고 검사를 강화했다(4·5층).** 독립 reviewer가 "tests 층을 건너뛴 구현"과 "새 파일이면 무엇이든 통과"를 높음으로 짚었다. 그래서 구현 층은 증명 테스트가 `main`에 먼저 있어야 통과하고(`plan-first`), 새 파일은 `acceptance/<기능>/*Test.java`이면서 스프링 빈 어노테이션이 없을 때만 잠금을 통과한다. plan-check는 증명 줄의 ID가 지정 클래스의 `@DisplayName`에 있는지, 표 밖의 인수 테스트 클래스가 없는지도 본다. 머지한 작업 폴더의 intent·spec 수정은 훅만이 아니라 CI(`plan-first`)도 막는다.
6. **자기 작업 브랜치의 plan 수정은 관문에서 뺐다.** "같은 커밋에서 plan 갱신"(WF-03)이 그 구현 층을 통째로 관문으로 만들지 않게. 벗어난 것은 reviewer와 PR "볼 곳"이 짚는다.
7. **옛 경로가 남은 곳(WF-08·WF-10 증명의 예외).** 잠긴 파일이라 고치지 않았다: auth·settings 인수 테스트 javadoc, `acceptance/support/FakeProviders.java`·`ApiAssertions.java` 주석, V1·V2 마이그레이션 주석, `docs/dev/decisions/README.md` 결정 목록(경로 안내 한 줄을 더함), `docs/dev/roadmap.md` 0단계 기록. 링크가 아니라 주석과 기록이라 동작에는 영향이 없다.

8. **CI가 짚은 것(4층).** 색인 잡이 시험은 PR에서, 스크립트는 main에서 가져와 섞여 실패했다. 시험과 스크립트를 한 출처에서 가져오게 했다. `plan-first`가 `ios/CLAUDE.md` 같은 문서를 코드로 셌다. `.md`는 빼게 했다.

9. **spec·plan 템플릿을 지웠다(WF-01의 "템플릿 셋"과 다름).** Claude 플레이북은 intent만 "합의된 템플릿"을 두고, spec은 프롬프트로, plan은 플랜 모드의 결과를 그대로 커밋한다. 그래서 `_template/`에는 `intent.md`만 남기고, spec은 기계가 읽는 필수 요소(ID 선언과 요구사항 표)만, plan은 절 넷(바꿀 파일, 작업 순서, 위험, 증명)만 `docs/work/README.md`에 정했다. `/work`의 plan 단계는 플랜 모드로 세우고 승인된 최종본을 그대로 남긴다.

10. **증명 검사를 plan의 표가 아니라 `@DisplayName`으로 바꿨다(WF-06과 다름).** 플레이북 강의 4의 plan 예시는 증명을 문장 한 줄로 쓴다. 표 모양을 강제하면 플랜 모드 결과를 그대로 남기자는 것과 부딪힌다. 그래서 `plan-check`는 spec이 선언한 기능 ID마다 그 ID로 시작하는 `@DisplayName`의 인수 테스트가 있는지만 보고(plan에 "앱에서 확인"으로 적은 ID는 예외), `plan-first`는 구현 층 전에 그 테스트가 `main`에 있는지를 본다. 줄 단위로 뜻이 맞는지는 `spec-auditor`가 맡는다. 같이 고친 것: ID 정규식이 한글 조사(`SET-04가`) 앞에서도 ID를 찾게 했다.
11. **1~3층(#34~#36)이 머지된 뒤 1층에 더한 커밋 하나(README "절 넷", ADR 문구)는 4층으로 옮겼다.**

## 머지 뒤 사람이 할 일

- 브랜치 보호 필수 검사에 `work-index`, `plan-first` 추가
- (`tests-approved` 라벨은 남긴다. 위 1번)
