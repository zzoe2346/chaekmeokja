"""테스트 이름 읽기와 Verify 번호 찾기. ship_check.py와 red_check.py가 같이 쓴다.

소스의 @DisplayName 글자와 JUnit 결과(XML)의 이름은 늘 같지 않다(이스케이프 `\\'`, 이어 붙인 문자열 등).
그래서 이름 전체를 맞대지 않고, Java 문자열을 풀어서 읽고 "테스트 클래스 + Verify 번호"로 맞춘다.
"""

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
