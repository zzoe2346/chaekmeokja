---
paths:
  - "server/src/test/**"
---

# 서버 테스트를 다룰 때

- 쓰는 법, 판정 줄과 준비 줄, 기계 검사, 함정은 [`docs/dev/testing.md`](../../docs/dev/testing.md) 한 곳에 있다. 이 파일을 고치기 전에 읽는다.
- 채점 파일(`ArchitectureRulesTest`, `ModularityTest`, `TestcontainersConfiguration`)을 고치면 `pr-check`가 block한다. 목록의 출처는 `scripts/pr_check.py`의 `SCORING_FILES`.
- 테스트 커밋 뒤 구현 커밋은 있던 테스트 파일을 건드리지 않는다(`pr-check`의 commits 검사, 판정 줄을 고치면 test-weakening block).
