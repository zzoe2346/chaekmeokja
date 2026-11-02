---
name: pr
description: 현재 브랜치(스택의 층)의 변경으로 PR 설명을 만들고, reviewer가 판단한 위험 라벨과 인라인 코멘트를 단다. 사람이 짚은 줄만 보고 머지할 수 있게 한다.
argument-hint: "[기준 브랜치, 기본은 스택의 아래 층 또는 main]"
---

# /pr $ARGUMENTS

사람은 관문 PR과 위험 라벨이 붙은 층만 본다(`docs/dev/git.md` "리뷰와 머지"). PR 설명과 라벨은 사람이 **어느 줄을 보면 되는지, 나머지는 왜 안 봐도 되는지**를 알게 하는 것이 목적이다.

## 1. 모으기

- 기준 브랜치: 인자가 없으면 스택의 아래 층(`gh stack view --json`의 바로 아래 브랜치), 스택이 아니면 `main`.
- 작업 폴더 브랜치(`work/<폴더>/<층>`)면 `docs/work/<폴더>/plan.md`를 읽는다. 바뀐 파일이 그 층의 "바꿀 파일"과 다르면 PR에 적는다.
- 기준과 비교: `git log`, `git diff --stat`, `git diff`. 관련 기능·정책 ID, 고친 문서, 테스트 결과(못 돌렸으면 왜).
- `reviewer` 에이전트를 아직 안 돌렸으면 기준 브랜치를 넘겨 돌린다. 위험 라벨, 줄마다 질문과 답, 안 봐도 될 곳을 받는다.

## 2. 크기와 관문 확인

- 테스트를 뺀 변경이 400줄을 넘거나, 한 문장으로 설명되지 않으면 층을 나누자고 먼저 제안한다.
- 관문 파일(`.github/gate-paths.txt`)과 기능 코드가 섞였으면 관문 변경을 아래 층으로 뗀다. 섞인 채로 올리면 기능 코드까지 사람이 전부 읽어야 한다. 예외: 인수 테스트의 `@Tag("pending")` 삭제, 새 인수 테스트 파일(tests 층), 계획에서 벗어나 고친 자기 작업 폴더의 `plan.md`.

## 3. 설명 쓰기

`.github/pull_request_template.md`의 네 절을 채운다. 작업 폴더 브랜치면 맨 위에 `작업: docs/work/<폴더>/ · 층 <이름>`을 적는다.

- **한눈에**: 3줄 이내. 코드를 모르는 사람이 읽어도 알게. 스택이면 이 층이 맡는 것 한 문장.
- **볼 곳**: `reviewer`가 붙인 라벨마다 한 줄(라벨, 파일:줄, 질문 요약). 관문 파일이 있으면 "위험:관문, 코드 전부". 없으면 "없음".
- **안 봐도 될 곳**: 라벨이 없는 파일과 지켜 주는 장치. 장치가 없는 파일은 여기 두지 않는다(`docs/dev/risk.md` "누가 어떻게 쓰나").
- **테스트와 범위**: 테스트 결과, 바뀐 테스트 기대값(`git diff`에서 테스트 단언이 바뀐 곳), reviewer 지적 수와 남긴 이유, 범위 밖 변경.

## 4. 올리기

- PR 제목은 커밋 형식(`종류(모듈): 무엇을 (ID)`). squash merge되므로 제목이 `main`의 커밋 메시지가 된다.
- 사람이 PR을 만들라고 했을 때, 또는 `/build-stage` 안에서만 GitHub에 올린다. 아니면 설명을 보여 주기만 한다.
- 스택이면 `gh stack submit --auto`로 올리고 `gh pr edit <번호> --body-file`로 설명을 채운다. 스택이 아니면 `gh pr create --body-file`.
- **위험 라벨**: `reviewer`가 붙인 라벨을 단다. 없는 라벨은 먼저 만든다.
  ```bash
  gh label create "위험:권한" --color D93F0B --description "docs/dev/risk.md" 2>/dev/null || true
  gh pr edit <번호> --add-label "위험:권한"
  ```
  `위험:관문`은 CI(`gate-check`)만 붙이고 뗀다. AI는 손대지 않는다.
- **인라인 코멘트**: 라벨의 근거 줄마다 질문과 답을 리뷰 코멘트 하나로 묶어 단다(`event: COMMENT`, 승인하지 않는다).
  ```bash
  # review.json: {"event":"COMMENT","body":"위험 라벨 근거(reviewer)","comments":[{"path":"…","line":42,"side":"RIGHT","body":"위험:권한 · 질문: … · 답: … (확인: Ses01…Test)"}]}
  gh api repos/{owner}/{repo}/pulls/<번호>/reviews --input review.json
  ```
- **새 커밋이 오면 다시 판단한다**: 리뷰를 고치거나, 아래 층을 바꿔 rebase해서 이 층의 diff가 바뀌면 `reviewer`를 다시 돌려 라벨과 인라인 코멘트를 고친다. 붙일 근거가 사라진 라벨은 뗀다(`위험:관문` 제외).
- 자동 머지를 켜지 않고, PR을 머지하지 않는다. 머지는 사람이 한다.
