---
paths:
  - "scripts/**"
  - ".claude/**"
  - ".github/**"
---

# 검사 (scripts/, .claude/, .github/)

- 이 폴더들을 고치면 `pr-check`가 block한다(checks).
- 끝내기 전에 `python3 -I scripts/test_scripts.py`와 `python3 -I scripts/test_pr_check.py`(`.claude/hooks` 시험 포함)를 돌린다. CI에서는 `scripts-test`가 같은 것을 돌린다.
