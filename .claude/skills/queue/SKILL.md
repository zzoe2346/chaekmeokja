---
name: queue
description: 설계 대기열(/design으로 승인됐지만 아직 머지되지 않은 작업 폴더)을 순서대로 꺼내 /slice → /build → /ship으로 머지까지 돌린다. 꺼내기 전에 찾은 문제 수집함(docs/dev/lessons.md)을 먼저 비운다. 멈추면 알리고, 기대지 않는 다음 설계로 넘어간다. 대기열이 비면 끝난다.
disable-model-invocation: true
---

# /queue

사람은 `/design`으로 설계를 쌓기만 한다. 너는 쌓인 설계를 하나씩 꺼내 머지까지 가져간다. 구현은 한 번에 하나다. 마이그레이션 번호, `roadmap.md`, 공통 코드가 겹치기 때문이다. 스킬은 사람을 부르지 않고, 정한 것은 폴더의 `report.md`에 남긴다. 멈추는 것은 `/slice`의 시작 조건과 `/ship`의 검사뿐이다.

## 1. 대기열 보기

`git fetch origin`부터 한다. 아래 셋을 모두 만족하는 폴더가 대기열이다.

- 로컬 브랜치 `work/<폴더>/docs`가 있다: `git for-each-ref --format='%(refname:short)' 'refs/heads/work/*/docs'`
- 아직 머지되지 않았다: `git cat-file -e origin/main:docs/work/<폴더>/spec.md`가 실패한다.
- 아직 손대지 않았다: 그 폴더의 다른 층 브랜치(`work/<폴더>/<단위>`)도, 열린 PR(`gh pr list --head work/<폴더>/docs`)도 없다. 있으면 멈춘 채 사람을 기다리는 일이니 건너뛴다.

대기열마다 그 브랜치의 `spec.md`에서 `depends:`를 읽는다(줄이 없으면 none). 적힌 폴더가 모두 `origin/main`에 있으면 **꺼낼 수 있다**.

## 2. 수집함 먼저

`origin/main`의 `docs/dev/lessons.md`에서 상태 칸이 빈 줄을 위에서부터 처리한다. 줄마다:

1. `main`에서 `fix/guard-<짧은 영어 이름>` 브랜치를 만든다.
2. lessons.md의 "막는 층"을 위에서부터 보고, 이 문제를 막을 수 있는 가장 센 층을 고른다.
3. 막는 것을 만든다. **일부러 어긴 코드로 검사가 실패하는 것을 보고** 그 출력을 남긴 뒤, 어긴 코드는 되돌린다. `cd server && ./gradlew test`가 통과해야 한다.
4. 그 줄의 막는 곳 칸을 채운다. 커밋 `fix(<모듈>): <무엇>을 <층>으로 막기`, PR을 연다(`.github/pull_request_template.md`, Verify 절은 지운다). PR 번호를 상태 칸에 적어 같은 PR에 커밋한다.
5. 바뀐 파일이 `server/src/`와 `docs/dev/lessons.md`뿐이면 `gh pr checks <PR> --required --watch`로 기다렸다가 초록이면 `gh pr merge <PR> --squash`로 머지한다. 그 밖의 파일(스킬, CI, 빌드 설정, 다른 문서)을 바꿨으면 머지하지 않고 알린다(사람이 "머지해"라고 하면 머지한다). 기다리지 않고 다음으로 간다.

막을 방법을 정할 수 없으면(판단이 필요하거나 범위가 크면) 그 줄은 건너뛰고 알린다.

## 3. 하나 꺼내서 돌리기

1. 꺼낼 수 있는 폴더 중 `docs/dev/roadmap.md`의 순서가 가장 앞인 것, 같으면 폴더 날짜가 이른 것을 고른다.
2. **앞 기능이 정한 것과 부딪히는지 본다.** depends 폴더의 `report.md` Assumptions와 Changes를 `main`에서 읽는다(`git show origin/main:docs/work/<폴더>/report.md`, 없으면 건너뛴다). 이 spec과 어긋나는 것이 있으면 이 폴더는 건너뛰고 알린다.
3. `.claude/skills/slice/SKILL.md`를 읽고 `$ARGUMENTS` 자리에 폴더 이름을 넣어 그대로 한다. `/slice`는 `/build`로, `/build`는 `/ship`으로 이어진다.
4. `/ship`이 머지했으면 1로 돌아간다. 어느 스킬이든 멈췄으면 그 스킬이 알린 뒤, 그 폴더와 그 폴더에 기대는 폴더는 이번 차례에서 빼고 1로 돌아간다.

진행 상황은 git 브랜치와 PR이 기록한다. 대화가 길어져 요약되더라도 1부터 다시 보면 이어 갈 수 있다.

## 4. 끝

꺼낼 수 있는 폴더가 없으면 끝낸다. 보여 줄 것:

- 이번에 머지한 폴더와 PR 번호
- 멈춘 폴더와 이유, 사람이 할 일(멈춘 스킬이 보여 준 것을 한 줄로)
- depends를 기다리는 폴더와 무엇을 기다리는지
- 연 막는 PR 중 사람이 머지해야 하는 것

`PushNotification` 도구가 있으면 한 줄로 알린다(`/queue 끝: 머지 <n>개, 멈춤 <n>개`). 새 설계가 쌓이면 사람이 `/queue`를 다시 부른다.

## 알릴 때

`PushNotification` 도구가 있으면 한 줄로 보내고, 없으면 대화에 남긴다. 알린 뒤 기다리지 않고 다음 차례로 간다.

## 하지 않는 것

- 구현을 둘 이상 동시에 돌리지 않는다.
- 멈춘 폴더를 사람의 답 없이 다시 돌리지 않는다.
- 도메인이 `worker`나 `ios`인 폴더는 꺼내지 않는다(CI가 없다). 대기열에 있으면 끝에 목록으로만 보여 준다.
- `main`에 직접 푸시하지 않는다. GitHub 자동 머지를 켜지 않는다.
