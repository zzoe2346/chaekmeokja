---
name: work
description: Todo의 Linear 이슈 하나를 PR 하나로 만든다. 테스트 먼저(test-writer) → 실패 확인(red_check) → 구현 → 리뷰 둘(done-reviewer·risk-reviewer) → PR. 계획 파일을 남기지 않는다. 머지는 CI의 pr-check가 한다. 에이전트는 사람이 Todo로 옮긴 이슈에만, blocked-by가 Done인 순서대로 부른다.
argument-hint: "<SEO-n>"
---

# /work $ARGUMENTS

이슈 본문이 기준이다. Done when이 채점 기준, Not doing이 범위다. 사람을 부르지 않는다. 모호한 것은 이슈에 가장 가깝게 정하고 PR 본문에 적는다. 머지 판정은 `pr-check`가 한다(`CONTRIBUTING.md` "머지"). 여기서 다시 판정하지 않는다.

## 0. 시작

- 이슈를 읽는다(본문, 댓글, 관계). Todo나 In Progress가 아니면 멈춘다.
- blocked-by가 Done이 아니면 멈추고 무엇을 기다리는지 이슈 댓글로 남긴다.
- `git fetch origin`. `origin/main`의 마지막 마이그레이션 번호를 본다(`server/src/main/resources/db/migration/`). 새 마이그레이션은 그다음 번호.
- `origin/main`에서 브랜치 `종류/seo-n-<짧은 이름>`. 이슈를 In Progress로.
- `origin/try/SEO-n`이 있으면 참고용으로 diff를 본다(`git diff origin/main...origin/try/SEO-n`). 그대로 가져오지 않는다.
- 고칠 폴더의 rule(`.claude/rules/<폴더>.md`, 테스트면 `tests.md`와 폴더별 테스트 rule)을 읽는다.

## 1. 테스트 먼저

1. `test-writer`를 새로 띄운다. 넘길 것: 이슈 본문, 같은 기능의 기존 테스트 경로, iOS·워커면 테스트가 부를 공개 이름(있는 타입은 실제 선언 줄). 구현 생각은 넘기지 않는다.
2. 돌아온 Done when→테스트 짝 목록을 PR 본문 Verification 표의 재료로 둔다.
3. 커밋 `test: <무엇> (SEO-n)`. 테스트 폴더 밖은 넣지 않는다.
4. `python3 -I scripts/red_check.py <그 커밋>`. iOS 기기는 `--device '<시뮬레이터 이름>'`이나 `RED_CHECK_DEVICE`로 고른다(없으면 `iPhone 17`). 구현 없이 통과한 테스트는 이유를 붙여 test-writer에게 다시 맡긴다. 그래도 통과하면 PR 본문 Not tested에 이유와 함께 적는다.

## 2. 구현

- 테스트를 통과할 만큼만. 테스트 파일은 고치지 않는다. 준비(로그인·시계·데이터 넣기) 때문에 실패하면 test-writer에게 "준비 고치기"로 맡기고 `test: … 준비 고침 (SEO-n)` 커밋.
- 고친 폴더 rule의 테스트·포맷 검사를 다 돌려 통과를 본다.
- 커밋 `<종류>: <무엇> (SEO-n)`. M이면 Done when 묶음마다 커밋 하나.

## 3. 리뷰

`done-reviewer`와 `risk-reviewer`를 동시에 띄운다. 넘길 것: `git diff origin/main...HEAD` 명령과 이슈 본문. 서로의 결과와 이 대화는 넘기지 않는다.

- High는 고치고 2의 검사부터 다시. 다시 하는 리뷰는 한 번.
- Medium은 틀리면 500·데이터 어긋남이면 고치고, 아니면 PR 본문에 남긴다. Low는 남기기만.
- risk-reviewer가 block을 올리면 `gh pr edit --add-label block`(올리기는 된다).

## 4. PR

- `gh pr create`, 제목 `종류: 무엇을 (SEO-n)`. ready로 연다.
- 본문:

```markdown
Fixes SEO-n

## Why
1~3문장.

## Verification
| Done when | 테스트 | 그 밖의 확인 |
| --- | --- | --- |
| <Done when 한 줄> | `<이 PR이 만든 테스트 이름>` | |
| <화면 항목> | | 스크린샷 (Linear) |

## Not tested
- 테스트가 확인하지 않는 것, 리뷰가 남긴 Medium·Low

## Notes
- 이슈에 없어 정한 것, 범위 밖을 고친 이유
```

- Verification의 테스트 칸에는 이 PR이 새로 만든 테스트 이름만(`pr-check`가 본다).
- iOS 화면을 바꿨으면 라이트·다크·가장 큰 글자 스크린샷을 이슈에 붙이고 표에 적는다(찍는 법은 `/try` 3).
- 이슈를 In Review로. 이슈 Agent notes에 PR 링크.

## 5. 끝

- `pr-check` 결과를 본다(`gh pr checks`). 실패면 고쳐 push. `block`이 붙었으면 사람에게 "볼 것 3줄"(무엇을, 왜 block인지, 되돌리기)과 함께 `block-approved`가 필요하다고 말한다. 에이전트는 붙이지 않는다.
- 머지되면 `try/SEO-n`이 있으면 지운다(`git push origin --delete try/SEO-n`, 워크트리도).

## 하지 않는 것

- plan·spec·report 같은 계획 파일 만들기.
- 머지, `block` 떼기, `block-approved` 붙이기.
- 머지된 테스트의 판정 줄 고치기(그러면 block). 있던 마이그레이션 고치기.
