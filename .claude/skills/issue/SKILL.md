---
name: issue
description: 사람과 GitHub 이슈를 쓰거나 다듬는다(gh issue). 나중에 할 일과 아직 정하지 않은 것을 둔다. 틀은 Why·Change·Done when·Not doing·Agent notes. 이슈 없이 바로 /work 해도 된다.
argument-hint: "<하려는 일 한 줄, 또는 이슈 번호>"
disable-model-invocation: true
---

# /issue $ARGUMENTS

사람과 대화하며 이슈 하나를 쓴다. 번호면 `gh issue view <번호>`로 읽고 다듬는다(`gh issue edit`). 지금 바로 할 일이면 이슈를 만들지 않고 `/work`를 권한다.

## 틀

```markdown
## Why
누가 어떤 문제를 겪나. 왜 지금.

## Change
무엇이 달라지면 되나 (사용자 눈으로).

## Done when
- [ ] 확인할 수 있는 완료 조건 (테스트나 스크린샷으로 확인됨)

## Not doing
- 이번에 하지 않을 것

## Agent notes
- block 예측: <항목 | 없음>
- 크기: <S|M|L> — <근거>
```

## 쓰는 법

- 먼저 `.claude/rules/risk.md`를 읽는다. 걸리는 결정은 선택지와 장단점으로 보여 사람과 정한다.
- Why·Change·Done when·Not doing은 사람이 정한다. 비었거나 모호하면 묻는다. 한 번에 질문 셋까지.
- Done when은 한 줄에 하나, 고정값으로("적절히" 말고 상태 코드·문구·화면 이름). 남의 것·동시 요청·경계 같은 위험이 있으면 막히는 쪽과 되는 쪽을 한 줄에 짝으로.
- Agent notes는 네가 쓴다. 사람이 고친 값이 이긴다.
  - block 예측: `scripts/pr_check.py`의 block 항목(맨 위 `BLOCK_PATHS`와 스키마·API 계약·테스트 약화)에 걸릴 것 같은 것. 경로로 안 보이는 것(새 조회의 주인 조건, 새 외부 호스트, 새 개인정보 필드)도.
  - 크기: S = 도메인 하나, API·스키마 변경 없음, Done when 3개 이하. M = 도메인 둘 이상, 또는 깨지지 않는 API 추가, 또는 Done when 4개 이상. L = 배포 단위(서버·워커·iOS) 둘 이상, 또는 마이그레이션. 하나라도 맞으면 큰 쪽.
  - L이면 배포 단위마다 이슈를 나눠(서버 → 워커 → iOS 순) 제안한다.
- 만들기: 본문을 파일로 써서 `gh issue create --title "<한 줄>" --body-file <파일>`. 라벨은 저장소에 있는 것만 붙인다(`gh label list`).
- iOS 화면이라 보고 골라야 하면 `/try`를 권한다.

## 끝

이슈 링크와 Agent notes 두 줄을 보여 준다.
