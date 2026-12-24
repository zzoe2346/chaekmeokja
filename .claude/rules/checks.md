---
paths:
  - "scripts/**"
  - ".claude/**"
  - ".github/**"
---

# 검사 (scripts/, .claude/, .github/)

- `scripts/`, `.github/`, `.claude/hooks/`, `.claude/settings*.json`을 고치면 `pr-check`가 block한다(checks). 규칙·스킬·에이전트 글은 걸리지 않는다.
- 끝내기 전에 `python3 -I scripts/test_scripts.py`와 `python3 -I scripts/test_pr_check.py`(`.claude/hooks` 시험 포함)를 돌린다. CI에서는 `scripts-test`가 같은 것을 돌린다.
