"""테스트 이름 읽기와 Verify 번호 찾기. ship_check.py와 red_check.py가 같이 쓴다.

Java는 @DisplayName("…"), Swift는 @Test("…"), Python(워커)은 @pytest.mark.display("…")에서 이름을 읽는다.
소스의 @DisplayName 글자와 JUnit 결과(XML)의 이름은 늘 같지 않다(이스케이프 `\\'`, 이어 붙인 문자열 등).
그래서 이름 전체를 맞대지 않고, Java 문자열을 풀어서 읽고 "테스트 클래스 + Verify 번호"로 맞춘다.
"""

import ast
import re

_LITERAL = r'"(?:[^"\\]|\\.)*"'
# @DisplayName("…") 또는 @DisplayName("…" + "…"). 한 줄 안에서만 본다.
_DISPLAY_NAME = re.compile(r'@DisplayName\(\s*(%s(?:\s*\+\s*%s)*)\s*\)' % (_LITERAL, _LITERAL))
_ESCAPES = {"n": "\n", "t": "\t", "r": "\r", "b": "\b", "f": "\f", "s": " ", "0": "\0",
            "'": "'", '"': '"', "\\": "\\"}
_FEATURE_ID = re.compile(r'^(P-)?[A-Z]+-\d+$')
# 낱말 안의 V 번호. 뒤에 한글 조사나 가운뎃점이 붙어도(`V12는`, `V12·V13`) 읽고, 더 긴 낱말 속(`XV12`)은 뺀다
_VERIFY = re.compile(r'(?<![A-Za-z0-9])V(\d+)(?!\d)')


def java_string(body):
    """따옴표 안 글자의 Java 이스케이프를 푼다(`\\'` → `'`, `\\u00e9` → `é`)."""
    out, i = [], 0
    while i < len(body):
        c = body[i]
        if c == "\\" and i + 1 < len(body):
            nxt = body[i + 1]
            if nxt == "u":
                j = i + 1
                while j < len(body) and body[j] == "u":
                    j += 1
                code = body[j:j + 4]
                if re.fullmatch(r'[0-9a-fA-F]{4}', code):
                    out.append(chr(int(code, 16)))
                    i = j + 4
                    continue
            elif nxt in _ESCAPES:
                out.append(_ESCAPES[nxt])
                i += 2
                continue
        out.append(c)
        i += 1
    return "".join(out)


def display_name(line):
    """줄에 @DisplayName이 있으면 풀어 읽은 이름, 없으면 None."""
    m = _DISPLAY_NAME.search(line)
    if not m:
        return None
    return "".join(java_string(lit[1:-1]) for lit in re.findall(_LITERAL, m.group(1)))


# @Test("…") 또는 @Test("…", .tags(…), arguments: …). 첫 인자가 문자열일 때만 이름이다
_SWIFT_TEST = re.compile(r'@Test\(\s*(%s)' % _LITERAL)
_SWIFT_ESCAPES = {"n": "\n", "t": "\t", "r": "\r", "0": "\0", "'": "'", '"': '"', "\\": "\\"}


def swift_string(body):
    """따옴표 안 글자의 Swift 이스케이프를 푼다(`\\"` → `"`, `\\u{e9}` → `é`). 보간 `\\(x)`는 그대로 둔다."""
    out, i = [], 0
    while i < len(body):
        c = body[i]
        if c == "\\" and i + 1 < len(body):
            nxt = body[i + 1]
            m = re.match(r'u\{([0-9a-fA-F]{1,8})\}', body[i + 1:])
            if m:
                out.append(chr(int(m.group(1), 16)))
                i += 1 + m.end()
                continue
            if nxt in _SWIFT_ESCAPES:
                out.append(_SWIFT_ESCAPES[nxt])
                i += 2
                continue
        out.append(c)
        i += 1
    return "".join(out)


def swift_test_name(line):
    """줄에 이름을 단 @Test("…")가 있으면 풀어 읽은 이름, 없으면 None(@Test만 있으면 함수 이름이 결과 이름이다)."""
    m = _SWIFT_TEST.search(line)
    if not m:
        return None
    return swift_string(m.group(1)[1:-1])


# @pytest.mark.display("…") 또는 '…'. 접두어(r·u)가 붙어도 읽고, 한 줄 안의 문자열 하나만 본다
_PY_LITERAL = r'[rRuU]?(?:"(?:[^"\\\n]|\\.)*"|\'(?:[^\'\\\n]|\\.)*\')'
_PYTEST_DISPLAY = re.compile(r'@pytest\.mark\.display\(\s*(%s)\s*\)' % _PY_LITERAL)


def pytest_display_name(line):
    """줄에 @pytest.mark.display("…")가 있으면 풀어 읽은 이름, 없으면 None.
    워커 conftest.py가 이 글을 JUnit testcase 이름으로 바꾼다(worker-foundation spec "테스트")."""
    m = _PYTEST_DISPLAY.search(line)
    if not m:
        return None
    try:
        value = ast.literal_eval(m.group(1))
    except (ValueError, SyntaxError):
        return None
    return value if isinstance(value, str) else None


# 이름 인자를 다음 줄로 감싼 시작 줄. swift-format은 긴 `@Test("…")`를 `@Test(` / `"…"` / `)`로 쓴다
_WRAPPED_OPEN = re.compile(r'@(?:Test|DisplayName|pytest\.mark\.display)\(\s*$')


def join_wrapped(lines):
    """`@Test(`처럼 여는 괄호에서 끝난 줄을 다음 줄과 이어 붙인다. 나머지 줄은 그대로 둔다."""
    out, i = [], 0
    while i < len(lines):
        line = lines[i]
        if _WRAPPED_OPEN.search(line) and i + 1 < len(lines):
            out.append(line.rstrip() + lines[i + 1].strip())
            i += 2
            continue
        out.append(line)
        i += 1
    return out


def test_name(path, line):
    """파일 종류에 맞게 읽은 테스트 이름. .swift는 @Test, .py는 @pytest.mark.display, 나머지는 @DisplayName"""
    if path.endswith(".swift"):
        return swift_test_name(line)
    if path.endswith(".py"):
        return pytest_display_name(line)
    return display_name(line)


def verify_ids(name):
    """이름 첫머리의 Verify 번호들(int 집합). 없으면 빈 집합.

    첫머리는 기능·정책 ID(`REV-03 V12`, `P-REV-01 V12`) 또는 spec이 Verify 줄에 붙인 ADR 번호(`ADR 0013 V40`)이고,
    V 번호는 앞 다섯 낱말 안에 있어야 한다. 설명 속에 지나가듯 쓴 V 번호는 세지 않는다.
    """
    words = name.split()
    feature = bool(words) and _FEATURE_ID.match(words[0])
    adr = len(words) > 1 and words[0] == "ADR" and re.match(r'^\d+$', words[1])
    if not (feature or adr):
        return set()
    return {int(v) for w in words[:5] if w.startswith("V") for v in _VERIFY.findall(w)}
