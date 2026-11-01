#!/usr/bin/env python3
""""pending은 모두 실패" 검사 (ADR 0017).

인수 테스트는 구현보다 먼저 머지되므로, 그때는 모두 실패해야 한다. 구현이 없는데 통과하는 테스트는
아무것도 확인하지 않는다(응답이 비어도 통과하는 단언 등). ./gradlew test -PincludePending의 JUnit XML 결과를 읽어
통과한 테스트가 하나라도 있으면 실패한다. 결과가 없거나 실행된 테스트가 0개(컴파일 실패 등)여도 실패한다.
건너뛴 테스트(@Disabled, assume 실패)도 실패로 친다. 아무것도 확인하지 않고, 태그를 뗀 뒤에도 계속 건너뛰어 초록으로 남기 때문이다.

사용법: pending-must-fail.py <JUnit XML 폴더> [--allow-empty]   (예: server/build/test-results/test)
  --allow-empty: 실행된 테스트가 0개여도 통과. 지원 코드(acceptance/support)만 바뀌어 pending 테스트가 아직 없을 수 있을 때
"""

from __future__ import annotations

import sys
import xml.etree.ElementTree as ET
from pathlib import Path


def main() -> int:
    results = Path(sys.argv[1])
    allow_empty = "--allow-empty" in sys.argv[2:]
    files = sorted(results.glob("TEST-*.xml")) if results.exists() else []

    print("## pending은 모두 실패")
    print()
    if not files and allow_empty:
        print("지원 코드만 바뀌었고 pending 테스트가 아직 없어요.")
        return 0
    if not files:
        print(f"테스트 결과가 없어요({results}). 컴파일이 실패했거나 테스트를 찾지 못했어요. 위 Gradle 로그를 보세요.")
        return 1

    total = 0
    passed: list[str] = []
    skipped: list[str] = []
    for f in files:
        for case in ET.parse(f).getroot().iter("testcase"):
            total += 1
            name = f"{case.get('classname')} > {case.get('name')}"
            if case.find("skipped") is not None:
                skipped.append(name)
            elif case.find("failure") is None and case.find("error") is None:
                passed.append(name)

    if total == 0 and allow_empty:
        print("지원 코드만 바뀌었고 pending 테스트가 아직 없어요.")
        return 0
    if total == 0:
        print("실행된 pending 테스트가 0개예요.")
        return 1
    if passed or skipped:
        if passed:
            print(f"구현이 없는데 통과한 테스트가 {len(passed)}개 있어요({total}개 중). 아무것도 확인하지 않는 테스트예요:")
            print()
            for name in passed:
                print(f"- `{name}`")
            print()
        if skipped:
            print(f"건너뛴 테스트가 {len(skipped)}개 있어요(@Disabled, assume). 인수 테스트는 건너뛰지 않아요:")
            print()
            for name in skipped:
                print(f"- `{name}`")
        return 1
    print(f"pending 테스트 {total}개가 모두 실패했어요(구현 전이라 맞아요).")
    return 0


if __name__ == "__main__":
    sys.exit(main())
