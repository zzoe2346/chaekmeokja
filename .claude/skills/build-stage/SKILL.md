---
name: build-stage
description: plan.md가 머지된 작업 폴더 하나를 끝까지 자율로 구현한다. plan의 층대로 맨 아래 인수 테스트(plan의 증명)부터 구현 층까지 GitHub 스택으로 쌓고, 위험 라벨을 붙이고, 머지는 사람에게 남긴다. 멈춤 조건에서만 사람을 부른다.
argument-hint: "<작업 폴더 이름, 예: 2026-10-30-library>"
disable-model-invocation: true
---

# /build-stage $ARGUMENTS

너는 이 작업의 오케스트레이터다. 사람은 이미 `docs/work/$ARGUMENTS/`의 intent, spec, plan을 머지해 승인했다(`/work`). 이제 plan대로 층을 쌓아 끝까지 만든다. 아래 "멈춤 조건"에 걸릴 때만 사람을 부른다. 스택 명령은 `gh-stack` 스킬을 따른다(`--json`, `--auto`, `--yes`).

## 0. 시작 조건 확인

하나라도 아니면 시작하지 않고, 무엇이 빠졌는지 목록으로 보여 준다.

- `main`이 최신이고 작업 트리가 깨끗하다.
- `main`의 `docs/work/$ARGUMENTS/plan.md`에 "층과 바꿀 파일"이나 "증명" 절이 있다(CI `plan-first`가 같은 것을 본다).
- `gh stack`과 그 스킬이 설치돼 있다(`gh extension install github/gh-stack`, `gh skill install github/gh-stack --all --agent claude-code --scope user`).
- `cd server && ./gradlew test`가 Docker와 함께 통과한다.
- CI와 브랜치 보호(필수 검사)가 있다. 라벨 없는 층은 필수 검사 통과를 근거로 머지하므로, 검사가 없으면 시작하지 않는다.
- 사람이 설계하는 4개 영역(루트 `CLAUDE.md`)을 건드리면 `docs/dev/decisions/`에 ADR이 있다.

## 1. 읽기

- `docs/work/$ARGUMENTS/`의 `intent.md`, `spec.md`, `plan.md`. 공통 지침 `docs/common/`(에러 코드, 상태 값, 데이터 모델, 모듈 경계). 고친 폴더의 `CLAUDE.md`.
- 다른 기능 ID를 참조하면 `python3 .github/scripts/work-index.py . --id <ID>`로 최신 spec을 찾아 읽는다.

## 2. tests 층 (맨 아래)

plan의 증명을 인수 테스트로 옮긴다. 사람은 이 증명을 승인했고 테스트 코드는 읽지 않으므로, 증명을 정확히 옮기는 것이 이 층의 일이다.

- 위치: plan "층과 바꿀 파일"에 적은 경로. 패키지는 기능 ID가 원래 속한 기능 이름에서 `-`를 뺀 것이다(`session-capture` → `sessioncapture`). 기존 ID를 바꾸는 작업도 그 ID의 원래 패키지에 둔다. 증명에 테스트 클래스 이름이 있으면 그대로.
- `acceptance.support.AcceptanceTest`를 상속하고 `api()`로 부른다. 경로는 spec 설계 절 그대로(앞의 `/v1`은 붙여 준다).
- **HTTP 요청과 응답 수준으로** 쓴다. 구현 클래스를 import하지 않는다. 사전 상태도 가능하면 API로 만든다. API로 만들 수 없는 상태(자동 종료, 워커 결과)는 `acceptance/support/`로 만들고 이유를 주석에 적는다. `support/`를 바꾸면 그것은 관문이라 따로 아래 층에 둔다.
- 에러는 `ApiAssertions.expectError(응답, 상태, "CODE")`. 단언은 `assert*`·`expect*`·AssertJ로, 테스트마다 하나 이상(`ArchitectureRulesTest`가 본다).
- `@DisplayName`은 `"<기능 ID> <상황> → <기대 결과>"`. 모든 테스트에 `@Tag("pending")`을 **한 줄에 따로** 붙인다.
- 증명의 항목마다 테스트 하나 이상. spec이 선언한 기능 ID마다 그 ID로 시작하는 `@DisplayName`이 있어야 한다("앱에서 확인"으로 적은 ID 빼고): 정상 흐름, 에러 코드, 경계값 양쪽, 동시 요청(스레드 여러 개가 실제로 겹치게), 엔드포인트마다 인증 없음 → 401과 다른 사용자의 리소스 → 404.
- **확인**: `./gradlew test -PincludePending`으로 새 테스트가 **모두 실패하는지** 본다(구현 없이 통과하는 테스트는 고친다). 기본 `./gradlew test`는 초록. `python3 .github/scripts/plan-check.py .` 통과. `spec-auditor`에 작업 폴더 이름을 넘겨 돌린다(이 대화의 맥락은 넘기지 않는다). "높음"은 고친다.

## 3. 구현 층

plan의 층 순서대로.

- **브랜치**: `work/$ARGUMENTS/<층>`. 첫 층은 `gh stack init`, 다음 층은 `gh stack add`. 아래 층을 고쳐야 하면 내려가(`gh stack down`) 커밋하고 `gh stack rebase --upstack`.
- **인수 테스트는 바꾸지 않는다.** 그 기능 ID의 **맨 위 층**에서 `@Tag("pending")` 줄만 뗀다. 그 밖의 줄을 바꿔야 하면 멈춤 조건 2다. 구현 층을 쓰기 시작한 뒤에는 아직 머지 전이라도 tests 층을 고치지 않는다.
- **내부 테스트**(도메인 규칙, 서비스 분기)는 자유롭게 더한다. 구현 전에 실패하는지 본다. 테스트를 지우거나 끄지 않는다.
- **구현**: 고친 폴더의 `CLAUDE.md`를 따른다. 쓰는 API·라이브러리 메서드가 실제로 있는지 빌드나 테스트로 확인한다.
- **plan에서 벗어나면** 같은 커밋에서 `plan.md`의 "계획에서 벗어난 것"에 이유와 함께 적는다(자기 작업 브랜치의 plan 수정은 관문이 아니다). PR "볼 곳"에도 적는다. 바꿀 파일 목록 밖의 모듈을 고쳐야 하면 멈춤 조건 4다.
- **맡기기**: 층 하나를 서브에이전트에 맡겨도 된다(가능하면 worktree 격리). 넘길 것은 작업 폴더, 층, 브랜치, 멈춤 조건. 돌아온 결과는 아래 관문으로 직접 확인한다.
- **관문** (모두 통과해야 그 층을 올린다)
  1. 그 폴더의 전체 테스트 통과(맨 위 층이면 이 기능의 인수 테스트, `ModularityTest`·`ArchitectureRulesTest` 포함).
  2. 머지된 인수 테스트 파일의 변경이 `@Tag("pending")` 삭제뿐이다.
  3. `reviewer` 에이전트(기준은 아래 층)의 "높음" 지적이 0개다. "중간"은 고치거나 고치지 않는 이유를 PR에 적는다.
  4. 공통 지침을 바꿨으면 spec "바뀐 공통 문서"와 맞다.
- **커밋**: `종류(모듈): 무엇을 (ID)`, 한국어.

## 4. 올리기

- 층이 다 되면 `gh stack submit --auto`, 층마다 `.claude/skills/pr/SKILL.md` 절차로 설명, 위험 라벨, 인라인 코멘트를 단다.
- **tests 층이 먼저 `main`에 들어가야** 구현 층의 CI `plan-first`가 초록이 된다(구현을 보고 테스트를 휘게 하는 길을 막는다). 머지 대기 목록에 tests 층을 맨 앞에 두고, 사람이 머지하면 `gh stack sync`로 위 층을 다시 올린다.
- 자동 머지를 켜지 않고 머지하지 않는다. 앞 층이 머지되면 `gh stack sync`.

## 멈춤 조건 (사람을 부르는 경우는 이것뿐)

1. spec에 답이 없거나 문서끼리 어긋난다.
2. 머지된 인수 테스트를 바꿔야 한다(테스트가 spec과 다르거나, 테스트로는 구현할 수 없다). 바꾸려면 사람의 `tests-approved` 라벨이 필요하다.
3. 같은 관문을 3번 시도해도 통과하지 못한다.
4. plan의 바꿀 파일 밖 모듈·폴더를 고쳐야 한다.
5. 새 인프라나 코드 모양을 바꾸는 라이브러리가 필요하다(그 밖의 라이브러리는 `server/CLAUDE.md` "라이브러리 고르기" 기준으로 고르고 PR에 적는다).
6. API 계약을 spec과 다르게 해야 한다. 새 작업 폴더(`/work`)가 필요하다.
7. 사람이 설계하는 영역인데 ADR에 없는 결정이 필요하다.
8. 스택을 쓸 수 없다(`gh stack submit`이 종료 코드 9).

멈출 때는 지금까지 만든 층과 PR, 멈춘 곳과 이유, 필요한 결정(선택지와 추천), 답을 받으면 어디서부터 다시 하는지를 보여 준다.

## 5. 끝

- **머지 대기 목록**: 아래 층부터 PR 번호, 한 문장, 라벨(없으면 "라벨 없음"), 볼 것(`위험:관문`: 코드 전부 / 위험 라벨: 인라인 코멘트를 단 줄 / 라벨 없음: CI와 reviewer 결과만), CI 결과, 남은 지적. 머지 명령: `gh stack merge <맨 위 PR> --yes --squash`.
- 모두 머지되면 `docs/dev/roadmap.md` 진행 상황을 체크한다.

## 하지 않는 것

- 관문을 통과하려고 인수 테스트를 고치거나, 테스트를 지우거나 끄지 않는다.
- 모듈 경계 검사를 통과하려고 내부 타입을 공개로 옮기기만 하거나, 검사 규칙을 고치지 않는다.
- `main`에 들어간 작업 폴더의 `intent.md`, `spec.md`를 고치지 않는다.
- `위험:관문`, `tests-approved` 라벨을 붙이거나 떼지 않는다.
- `main`에 직접 푸시하거나, PR을 머지하거나, 자동 머지를 켜지 않는다.
