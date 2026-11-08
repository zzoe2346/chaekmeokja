#!/usr/bin/env python3
"""xcodebuild 결과 묶음의 테스트 결과(JSON)를 JUnit XML로 바꾼다. ios-ci와 red_check.py가 쓴다.

쓰는 법:
    xcrun xcresulttool get test-results tests --path build/test.xcresult > build/tests.json
    python3 -I scripts/xcresult_junit.py build/tests.json build/junit/TEST-ios.xml

옮기는 규칙:
    classname  테스트를 담은 맨 바깥 스위트 이름(파일 이름과 같다). 안쪽 스위트의 테스트도 바깥 스위트로 센다
    name       테스트 표시 이름(@Test("…")의 글, 없으면 함수 이름)
    Passed → 통과, Failed → <failure>, Skipped → <skipped>, Expected Failure(withKnownIssue) → <skipped>
    그 밖(결과 없음 등)은 <error>로 둔다. 통과로 보이게 두지 않는다
Python 3.9 표준 라이브러리만 쓴다.
"""

import json
import sys
import xml.etree.ElementTree as ET
from pathlib import Path


def cases(data):
    """[(classname, name, 상태, 메시지)] 상태는 passed/failed/skipped/error"""
    out = []

    def walk(node, suite):
        kind = node.get("nodeType")
        if kind == "Test Suite" and suite is None:
            suite = node.get("name")
        if kind == "Test Case":
            result = node.get("result")
            msgs = [c.get("name", "") for c in node.get("children", [])
                    if c.get("nodeType") in ("Failure Message", "Skip Message", "Expected Failure")]
            status = {"Passed": "passed", "Failed": "failed", "Skipped": "skipped",
                      "Expected Failure": "skipped"}.get(result, "error")
            out.append((suite or "", node.get("name", ""), status, "\n".join(msgs) or (result or "")))
            return
        for c in node.get("children", []):
            walk(c, suite)

    for n in data.get("testNodes", []):
        walk(n, None)
    return out


def to_junit(rows):
    root = ET.Element("testsuite", name="ios", tests=str(len(rows)),
                      failures=str(sum(1 for r in rows if r[2] == "failed")),
                      errors=str(sum(1 for r in rows if r[2] == "error")),
                      skipped=str(sum(1 for r in rows if r[2] == "skipped")))
    for cls, name, status, msg in rows:
        tc = ET.SubElement(root, "testcase", classname=cls, name=name)
        if status == "failed":
            ET.SubElement(tc, "failure", message=msg[:200]).text = msg
        elif status == "skipped":
            ET.SubElement(tc, "skipped", message=msg[:200])
        elif status == "error":
            ET.SubElement(tc, "error", message=msg[:200])
    return ET.tostring(root, encoding="unicode")


def main():
    if len(sys.argv) != 3:
        print("쓰는 법: xcresult_junit.py <tests.json> <TEST-ios.xml>", file=sys.stderr)
        return 2
    data = json.loads(Path(sys.argv[1]).read_text())
    rows = cases(data)
    out = Path(sys.argv[2])
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text('<?xml version="1.0" encoding="UTF-8"?>\n' + to_junit(rows) + "\n")
    print("테스트 %d개 → %s" % (len(rows), out))
    return 0


if __name__ == "__main__":
    sys.exit(main())
