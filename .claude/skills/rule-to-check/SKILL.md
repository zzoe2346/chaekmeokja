---
name: rule-to-check
description: 사람이 고친 것(리뷰 지적, 손으로 고친 버그, 되풀이되는 실수)을 결정적 검사(ArchUnit, pr_check, 테스트)로 옮긴다. 일부러 깨서 검사가 실패하는 것을 보고, 같은 내용의 글은 지운다.
argument-hint: "<고친 것 한 줄, 또는 PR 번호 둘 이상>"
disable-model-invocation: true
---

# /rule-to-check $ARGUMENTS

글로 둔 규칙은 지켜지지 않는다. 되풀이되는 지적은 다시 나지 않게 검사로 바꾼다.

조건: 같은 지적이 PR 2개 이상에서 나왔고, diff만 보고 어긴 줄을 짚을 수 있을 때만 옮긴다. 한 번뿐이면 옮기지 않고 그렇다고 말한다.

## 1. 규칙 한 줄

- 고친 것을 읽고(PR diff, 커밋, 이슈) 규칙을 한 줄로 쓴다. 예: "컨트롤러는 Repository를 쓰지 않는다".
- 검사로 못 만드는 판단(말투 느낌, 설계 취향)이면 멈추고 그렇다고 말한다. 그런 것은 해당 폴더 rule(`.claude/rules/`)에 한 줄로 둔다.

## 2. 둘 곳 고르기

| 규칙 종류 | 검사 |
| --- | --- |
| 서버 코드 구조 (의존 방향, 애너테이션 자리, 금지 API) | `ArchitectureRulesTest`·`*ModuleDirectionTest` (ArchUnit) |
| PR 모양 (제목, 경로, 커밋 순서, block 경로) | `scripts/pr_check.py` + `scripts/test_pr_check.py` |
| iOS·워커 코드 | 그 폴더의 테스트(소스를 읽는 테스트 포함) |

- 실패 메시지가 고치는 법을 말하게 쓴다.

## 3. 깨서 확인

1. 검사를 더한다.
2. 규칙을 어기는 코드를 일부러 넣고 검사를 돌려 **실패하는 것을 본다**. 그 출력을 남긴다.
3. 어긴 코드를 지우고 다시 돌려 통과를 본다.
4. 지금 코드가 이미 어기고 있으면 같은 PR에서 고친다.

## 4. 글 지우기

- `CLAUDE.md`, `.claude/rules/`, `docs/`, 스킬에서 같은 내용의 문장을 찾아 지운다(`git grep`). 두 곳에 두면 어긋난다.

## 5. PR

- 제목 `test: <규칙> 검사로 옮기기` 또는 `chore: …`(pr_check면).
- 본문 `## Verification`: 새 검사가 테스트 이름(`@DisplayName`·`@Test("…")`)이 있는 테스트면 `테스트` 칸에, `test_pr_check.py` 시험이면 `그 밖의 확인` 칸에. 3의 실패 출력 한 줄을 같이. `scripts/`·`.claude/`·검사 파일을 고치면 `block`이 붙는다. 사람에게 `block-approved`가 필요하다고 말한다.
