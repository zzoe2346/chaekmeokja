---
paths:
  - "server/src/main/resources/db/migration/**"
---

# 마이그레이션을 다룰 때

- `main`에 들어간 파일은 고치지 않는다. 새 버전 파일(`V<다음 번호>__<설명>.sql`)로만 바꾼다(`server/CLAUDE.md` "데이터베이스", hook이 막는다).
- 더하기만 하는 것이 기본이다. 있던 테이블·칼럼을 지우거나 바꾸는 문장(DROP, RENAME, ALTER … TYPE, DELETE FROM)이 있으면 `pr-check`가 block한다.
- 번호는 `origin/main`의 마지막보다 커야 한다. rebase 뒤 겹치면 머지 전 파일의 번호를 올린다.
