---
name: work
description: 할 일 한 줄이나 GitHub 이슈 하나를 PR 하나로 만든다. 서버·워커 로직은 테스트 먼저(test-writer, red_check), iOS 화면은 구현 뒤 띄워서 스크린샷으로 확인한다. 리뷰는 위험 경로를 건드릴 때만 리뷰 에이전트, 그 밖은 /code-review 한 번. 계획 파일을 남기지 않는다. 머지는 CI의 pr-check가 한다.
argument-hint: "<할 일 한 줄, 또는 GitHub 이슈 번호>"
---

# /work $ARGUMENTS

받은 할 일이 기준이다. 사람을 부르지 않는다. 모호한 것은 할 일에 가장 가깝게 정하고 PR 본문에 적는다. 머지 판정은 `pr-check`가 한다(`CONTRIBUTING.md` "머지"). 여기서 다시 판정하지 않는다.

멈추는 때는 둘뿐이다.

- 같은 검사가 3번 실패하면 멈추고, 해 본 것을 적어 사람을 부른다.
- 리뷰는 3번까지. 그 뒤에는 새로 바뀐 diff만 본다.

## 0. 시작

- 이슈 번호면 `gh issue view <번호>`로 본문과 댓글을 읽는다. 한 줄이면 그 한 줄이 할 일이다.
- Done when을 한 줄에 하나씩 정한다(고정값으로: 상태 코드, 문구, 화면 이름). 이것이 PR 본문에 들어간다. 범위 밖으로 보이는 것은 하지 않고 PR 본문에 적는다.
- `git fetch origin`. `origin/main`의 마지막 마이그레이션 번호를 본다(`server/src/main/resources/db/migration/`). 새 마이그레이션은 그다음 번호.
- `origin/main`에서 브랜치 `종류/<짧은 이름>`.
- `origin/try/<짧은 이름>`이 있으면 참고용으로 diff를 본다(`git diff origin/main...origin/try/<짧은 이름>`). 그대로 가져오지 않는다.
- 고칠 폴더의 rule(`.claude/rules/<폴더>.md`, 테스트면 `tests.md`와 폴더별 테스트 rule)을 읽는다.

## 1. 테스트 먼저 (서버·워커 로직)

iOS 화면만 바꾸는 일은 이 절을 건너뛴다(2의 "띄워서 확인"). iOS여도 화면 밖 로직(저장, 계산, API 호출)은 여기를 따른다.

1. `test-writer`를 새로 띄운다. 넘길 것: Done when 목록, 같은 기능의 기존 테스트 경로, iOS·워커면 테스트가 부를 공개 이름(있는 타입은 실제 선언 줄). 구현 생각은 넘기지 않는다.
2. 돌아온 Done when→테스트 짝 목록을 PR 본문의 재료로 둔다.
3. 커밋 `test: <무엇>`. 테스트 폴더 밖은 넣지 않는다.
4. `python3 -I scripts/red_check.py <그 커밋>`. iOS 기기는 `--device '<시뮬레이터 이름>'`이나 `RED_CHECK_DEVICE`로 고른다(없으면 `iPhone 17`). 구현 없이 통과한 테스트는 이유를 붙여 test-writer에게 다시 맡긴다. 그래도 통과하면 PR 본문 Not tested에 이유와 함께 적는다.

## 2. 구현

- 테스트가 있으면 통과할 만큼만. 테스트 파일은 고치지 않는다. 준비(로그인·시계·데이터 넣기) 때문에 실패하면 test-writer에게 "준비 고치기"로 맡기고 `test: … 준비 고침` 커밋.
- 고친 폴더 rule의 테스트·포맷 검사를 다 돌려 통과를 본다.
- 띄워서 확인: iOS 화면을 바꿨으면 시뮬레이터에 띄워 라이트·다크·가장 큰 글자 스크린샷을 찍고 대화에 보인다. `verify` 스킬이 있으면 그것을 따르고, 없으면 `/try` 3의 찍는 법을 쓴다.
- 커밋 `<종류>: <무엇>`. 크면 Done when 묶음마다 커밋 하나.

## 3. 리뷰

기준은 루트 `REVIEW.md`다.

- 위험 경로(인증, 계정 삭제, 마이그레이션, API 계약, 개인정보, 외부 호출)를 건드렸으면 `risk-reviewer`를 띄운다. 넘길 것: `git diff origin/main...HEAD` 명령과 Done when 목록. 이 대화는 넘기지 않는다. Done when이 4개 이상이면 `done-reviewer`도 같이 띄운다.
- 그 밖은 `/code-review` 한 번.
- `Important`(High)는 고치고 2의 검사부터 다시. `Nit`(Medium·Low)는 PR 본문에 남긴다. `Pre-existing`은 고치지 않고 적기만 한다.
- risk-reviewer가 block을 올리면 `gh pr edit --add-label block`(올리기는 된다).

## 4. PR

- `gh pr create`, 제목 `종류: 무엇을`. ready로 연다. 이슈에서 왔으면 본문 첫 줄에 `Fixes #<번호>`.
- iOS 화면의 모양이나 움직임이 바뀌면 초안으로 열고, `verify` 스킬 "PR에 전후 화면 달기"대로 댓글을 단 뒤 ready로 바꾼다.
- 본문 틀은 `.github/pull_request_template.md`가 기준이다. 아래와 다르면 템플릿을 따른다.

```markdown
## Why
1~3문장.

## Testing
- <Done when 한 줄> — `<이 PR이 만든 테스트 이름>` 또는 스크린샷·직접 돌려 본 명령과 결과

## Risk and rollback
- 틀리면 무엇이 깨지나, 어떻게 되돌리나(revert로 되나, 데이터를 손봐야 하나)

## Not tested
- 테스트가 확인하지 않는 것, 리뷰가 남긴 Nit, 할 일에 없어 정한 것
```

- 테스트 이름은 이 PR이 새로 만든 것만 백틱으로 쓴다(`pr-check`가 본다).

## 5. 끝

- `pr-check` 결과를 본다(`gh pr checks`). 실패면 고쳐 push. `block`이 붙었으면 사람에게 "볼 것 3줄"(무엇을, 왜 block인지, 되돌리기)과 함께 `block-approved`가 필요하다고 말한다. 에이전트는 붙이지 않는다.
- 머지되거나 닫히면 `pr-media/<PR 번호>`가 있으면 지운다(`git push origin --delete pr-media/<PR 번호>`).
- 머지되면 `try/<짧은 이름>`이 있으면 지운다(`git push origin --delete try/<짧은 이름>`, 워크트리도).

## 하지 않는 것

- plan·spec·report 같은 계획 파일 만들기.
- 머지, `block` 떼기, `block-approved` 붙이기.
- 머지된 테스트의 판정 줄 고치기(그러면 block). 있던 마이그레이션 고치기.
