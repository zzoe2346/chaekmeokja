---
name: queue
description: 설계 대기열(/design으로 만들었지만 아직 머지되지 않은 작업 폴더)을 순서대로 꺼내 /slice → /build → /ship으로 머지까지 돌린다. 멈추면 알리고, 기대지 않는 다음 설계로 넘어간다. 대기열이 비면 끝난다.
disable-model-invocation: true
---

# /queue

사람은 `/design`으로 설계를 쌓기만 한다. 너는 쌓인 설계를 하나씩 꺼내 머지까지 가져간다. 구현은 한 번에 하나다. 마이그레이션 번호, `roadmap.md`, 공통 코드가 겹치기 때문이다. 스킬은 사람을 부르지 않고, 정한 것은 폴더의 `report.md`에 남긴다. 멈추는 것은 각 스킬의 시작 조건과, `/ship`이 두 번 고쳐도 남은 검사뿐이다. 멈춘 폴더는 사람이 몰아 보기에서 본다(`docs/work/README.md`).

## 1. 대기열 보기

```bash
git fetch origin
python3 -I scripts/queue_status.py
```

상태는 git 브랜치, PR, report.md의 `Stopped:` 줄에서만 읽는다(대화 기억에 두지 않는다). 상태의 뜻은 스크립트 맨 위 설명에 있다.

- `ready`만 꺼낸다. 스크립트가 보인 순서(spec의 `roadmap:` 번호 → 폴더 날짜) 그대로.
- `started`는 손댄 흔적이 있는 폴더다(plan만 있음, 층은 있고 PR 없음, PR 열림, `Stopped:`). 사람의 답 없이 다시 꺼내지 않고 끝에 이유와 함께 보여 준다. 사람이 "이어 가"라고 하면 `/build <폴더>`(이어 가기)를 부른다.
- `waiting`은 depends를 기다리고, `skipped`(worker, ios)와 `invalid`는 끝에 목록으로만 보인다.

## 2. 하나 꺼내서 돌리기

1. `ready` 중 맨 앞 폴더를 고른다.
2. **앞 기능이 정한 것과 부딪히는지 본다.** depends 폴더의 `report.md` Assumptions와 Changes를 `main`에서 읽는다(`git show origin/main:docs/work/<폴더>/report.md`, 없으면 건너뛴다). 이 spec과 어긋나는 것이 있으면 그 폴더 docs 브랜치의 report.md를 만들어 `Stopped: queue: <폴더>의 <무엇>과 어긋남`을 커밋하고 다음으로 간다(다음 `queue_status`에서 `started`로 보인다).
3. `.claude/skills/slice/SKILL.md`를 읽고 `$ARGUMENTS` 자리에 폴더 이름을 넣어 그대로 한다. `/slice`는 `/build`로, `/build`는 `/ship`으로 이어진다.
4. 어느 스킬이든 끝나면(머지했든 멈췄든) 1로 돌아가 스크립트를 다시 돌린다. 멈춘 폴더는 `Stopped:`나 브랜치로 `started`가 되어 다시 꺼내지지 않는다. 멈춘 폴더가 있어도 기대지 않는 다음 폴더는 돌린다. 마이그레이션 번호가 겹치면 `/ship` 검사 5가 늦게 머지되는 쪽을 막고, 그쪽 `/build` 이어 가기가 번호를 올린다.

대화가 길어져 요약되더라도 1부터 다시 보면 이어 갈 수 있다. 진행 상황은 모두 git과 PR에 있다.

## 3. 끝

꺼낼 수 있는 폴더가 없으면 끝낸다. 보여 줄 것:

- 이번에 머지한 폴더와 PR 번호
- 멈춘 폴더와 이유, 사람이 할 일(멈춘 스킬이 보여 준 것을 한 줄로)
- depends를 기다리는 폴더와 무엇을 기다리는지

`PushNotification` 도구가 있으면 한 줄로 알린다(`/queue 끝: 머지 <n>개, 멈춤 <n>개`). 새 설계가 쌓이면 사람이 `/queue`를 다시 부른다.

## 알릴 때

`PushNotification` 도구가 있으면 한 줄로 보내고, 없으면 대화에 남긴다. 알린 뒤 기다리지 않고 다음 차례로 간다.

## 하지 않는 것

- 구현을 둘 이상 동시에 돌리지 않는다.
- `ready`가 아닌 폴더를 사람의 답 없이 돌리지 않는다.
- 푸시·머지 규칙은 `docs/dev/git.md` "PR".
