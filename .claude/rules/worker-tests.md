---
paths:
  - "worker/tests/**"
---

# 워커 테스트를 다룰 때

공통 규칙은 `tests.md`. 명령은 `worker.md` "도구와 명령어".

- 서버처럼 `pr-check`가 머지한다. CI는 `worker-ci`(ruff, pytest + Testcontainers).
- 이름은 `@pytest.mark.display`로 단다. `conftest.py`가 이것을 JUnit 이름으로 바꾼다.
- 테스트 커밋은 `worker/tests/`만 바꾼다. 불러올 코드가 없어 모으기에서 실패한 파일은 구현 전 실패로 친다.
- 판정 줄: `assert`, `raises(`, `@pytest.mark.…`, `def test_`. 있던 테스트 파일에 판정을 끄는 줄(`pytest.skip`·`skipif`·`xfail`, `except`, `suppress(`, 값 없는 `return` 한 줄, `sys.exit(`)을 더하지 않는다. 주석이나 세 따옴표 문자열로 감싸도 판정 줄이 사라진 것으로 본다.
- 테스트는 서버 마이그레이션 SQL을 그대로 적용한 실제 PostgreSQL로 돈다. 스키마 사본을 두지 않는다.
- 채점 파일: 워커 `tests/`의 `conftest.py`, `test_boundaries.py`(목록은 `scripts/pr_check.py`의 `SCORING_FILES`).
