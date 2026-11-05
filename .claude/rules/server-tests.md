---
paths:
  - "server/src/test/**"
---

# 서버 테스트를 다룰 때

- 쓰는 법, 판정 줄과 준비 줄, 기계 검사, 함정은 [`docs/dev/testing.md`](../../docs/dev/testing.md) 한 곳에 있다. 이 파일을 고치기 전에 읽는다.
- 작업 폴더 흐름에서 채점 파일(`ArchitectureRulesTest`, `ModularityTest`, `TestcontainersConfiguration`, `ApplicationStartupTest`, `ErrorCodeDocTest`, `src/test/resources/`)은 고치지 않는다. 목록의 출처는 `scripts/ship_check.py` 맨 위.
- 테스트 커밋 뒤 구현 커밋은 있던 테스트 파일을 건드리지 않는다(`/ship` 검사 2).
