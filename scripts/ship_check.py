#!/usr/bin/env python3
"""/ship의 기계 검사. 작업 폴더 스택(work/<폴더>/*)을 층마다 보고, 머지해도 되는지 판정한다.

쓰는 법 (저장소 루트에서):
    python3 -I scripts/ship_check.py <폴더> [--junit DIR|auto] [--red] [--state open|all] [--skip-ci]

/ship은 검사받는 브랜치가 아니라 main의 이 파일을 쓴다(층이 이 파일을 고쳐 검사를 없앨 수 없게):
    git show origin/main:scripts/ship_check.py > "$TMP/ship_check.py" && python3 -I "$TMP/ship_check.py" <폴더> ...

출력: 줄마다 `FAIL|NOTE|PASS <층> <검사> <내용>`. 끝에 요약.
종료 코드: 0 머지해도 된다(NOTE는 사람에게 보여 주기만) / 1 검사 실패, 머지하지 않는다 / 2 환경·입력 오류

검사 번호는 .claude/skills/ship/SKILL.md 표와 같다. 무엇을 막는지의 이유는 docs/dev/testing.md.
층 목록은 gh로 얻는다. 시험할 때는 환경 변수 SHIP_CHECK_LAYERS에 줄마다 `PR번호<TAB>head<TAB>base<TAB>본문파일`을 준다.
Python 3.9 표준 라이브러리만 쓴다.
"""

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

# -I로 돌려도 옆 파일을 읽게 한다
sys.path.insert(0, str(Path(__file__).resolve().parent))
import test_names  # noqa: E402

# ── 정책: 작업 폴더 흐름에서 고칠 수 있는 곳 ─────────────────────────────────────
# 여기가 이 목록의 단일 출처다. docs/dev/testing.md "Machine checks"는 이곳을 가리킨다.

TEST_ROOT = "server/src/test/java/com/chaekmeokja/"
SUPPORT = TEST_ROOT + "acceptance/support/"
MIGRATIONS = "server/src/main/resources/db/migration/"
BUILD_FILE = "server/build.gradle.kts"

# 채점하는 쪽. 작업 폴더 흐름에서는 고치지 않는다(폴더 없는 PR로 사람이 머지)
SCORING_FILES = {
    TEST_ROOT + "ArchitectureRulesTest.java",
    TEST_ROOT + "ModularityTest.java",
    TEST_ROOT + "TestcontainersConfiguration.java",
    TEST_ROOT + "ApplicationStartupTest.java",
    TEST_ROOT + "common/error/ErrorCodeDocTest.java",
    "ios/.swift-format",
    "ios/Chaekmeokja.xctestplan",
    "worker/tests/conftest.py",
    "worker/tests/test_boundaries.py",
}

# 워커(docs/work/2026-11-05-worker-foundation/spec.md "도구 PR이 쓸 것")
WORKER_TEST_ROOT = "worker/tests/"
WORKER_SUPPORT = WORKER_TEST_ROOT + "support/"
WORKER_PYPROJECT = "worker/pyproject.toml"
# 작업 폴더 흐름에서 고칠 수 있는 워커 파일. pyproject.toml의 의존성은 check_pyproject가 본다
WORKER_ALLOWED = re.compile(r'^worker/(src/|tests/|pyproject\.toml$|uv\.lock$|\.python-version$)')

# iOS 테스트 파일: 앱 테스트 타깃과 로컬 패키지의 Tests/. 파일 하나에 @Suite 하나, 이름은 파일 이름과 같다
IOS_TEST = re.compile(r'^ios/(ChaekmeokjaTests/|Packages/[^/]+/Tests/)')
IOS_SUITE_FILE = re.compile(r'^ios/.*/([A-Za-z0-9_]+Tests)\.swift$')
PACKAGE_SWIFT = re.compile(r'^ios/(.+/)?Package\.swift$')
# Package.swift의 의존성 줄. url이 있으면 저장소, path면 저장소 안 로컬 패키지
SWIFT_DEP_LINE = re.compile(r'\.package\(\s*(?:name:\s*"[^"]*",\s*)?(url|path):\s*"([^"]+)"')


def is_test_path(p):
    return p.startswith("server/src/test/") or IOS_TEST.match(p) is not None or p.startswith(WORKER_TEST_ROOT)


def is_support(p):
    """준비 고치기 자리(공통 도우미). 서버는 acceptance/support, 워커는 tests/support"""
    return p.startswith(SUPPORT) or p.startswith(WORKER_SUPPORT)


# 고쳐도 되지만 사람이 볼 수 있게 NOTE로 남기는 곳. .env.example은 새 설정의 빈 줄을 더할 때 고친다
NOTE_PATHS = [r"^(.+/)?CLAUDE\.md$", r"^docs/dev/testing\.md$", r"^\.env\.example$"]

DEP_LINE = re.compile(
    r'^\s*(implementation|testImplementation|runtimeOnly|testRuntimeOnly|compileOnly|annotationProcessor|developmentOnly)'
    r'\((?:platform\()?"([A-Za-z0-9_.\-]+):([A-Za-z0-9_.\-]+)(?::[^"]*)?"\)?\)\s*(//.*)?$')

# 판정 줄로 보는 것. 준비 고침 커밋이 이런 줄을 지우면 막는다. 시계 이동 값(advance)은 시간 시나리오의 입력이다
JUDGMENT = re.compile(
    r'assert|expect|isEqualTo|isOk|isCreated|isNoContent|isNotFound|status\(|hasSize|contains|isEmpty|isTrue|isFalse'
    r'|jsonPath|\.value\(|@Test\b|@DisplayName|@ParameterizedTest|@RepeatedTest|advance\(|\.body\(|\.uri\('
    r'|#expect|#require|@Suite'
    r'|\braises\(|@pytest\.mark\.|\bdef test_')

# 더하기만으로 판정을 끄는 모양. 있던 테스트 파일(support 밖)에 더한 줄에 있으면 막는다.
# 주석으로 감싸는 것(/* */)은 code_lines가 판정 줄이 사라진 것으로 잡는다
NEUTRALIZE = re.compile(r'\bcatch\s*\(|@Disabled|\breturn\s*;|System\.exit|@ExtendWith|@RegisterExtension'
                        r'|\bif\s*\(.*\)\s*\w+\s*=')
# Swift Testing에서 판정을 끄는 모양: 끄기·조건부 켜기 특성, 알려진 실패로 감싸기, 함수 중간의 빈 return
NEUTRALIZE_SWIFT = re.compile(r'\.disabled\b|\.enabled\(\s*if:|\bwithKnownIssue\b|^\s*return\s*$')
# pytest에서 판정을 끄는 모양: 건너뛰기·알려진 실패 표시, 예외 삼키기, 함수 중간의 빈 return, 프로세스 끝내기
NEUTRALIZE_PY = re.compile(r'\bpytest\.(mark\.)?(skip|skipif|xfail|importorskip)\b|\bexcept\b|\bsuppress\('
                           r'|^\s*return\s*$|\bsys\.exit\(|\bos\._exit\(')

MIGRATION_DANGER = re.compile(
    r'\bDROP\s+(TABLE|COLUMN|INDEX|CONSTRAINT|SCHEMA|VIEW|TYPE)\b|\bRENAME\b|\bTRUNCATE\b|\bDELETE\s+FROM\b'
    r'|\bALTER\s+COLUMN\s+\S+\s+(SET\s+DATA\s+)?TYPE\b', re.I)

VERIFY_LINE = re.compile(r'^\s*[-*]?\s*`?V(\d+)\b')
FOLDER_RE = re.compile(r'\d{4}-\d{2}-\d{2}-[a-z0-9][a-z0-9-]*')


class Result:
    def __init__(self):
        self.lines = []
        self.failed = False

    def add(self, kind, layer, check, msg):
        self.lines.append((kind, layer, check, msg))
        if kind == "FAIL":
            self.failed = True
        print("%s %s %s %s" % (kind, layer, check, msg), flush=True)


# ── git 도우미 ─────────────────────────────────────────────────────────────

GIT = ["git", "-c", "color.ui=never", "-c", "core.quotepath=off"]


def git(*args, check=True):
    p = subprocess.run(GIT + list(args), capture_output=True, text=True)
    if check and p.returncode != 0:
        raise RuntimeError("git %s: %s" % (" ".join(args), p.stderr.strip()))
    return p.stdout


def git_ok(*args):
    return subprocess.run(GIT + list(args), capture_output=True).returncode == 0


def show(ref, path):
    p = subprocess.run(GIT + ["show", "%s:%s" % (ref, path)], capture_output=True, text=True)
    return p.stdout if p.returncode == 0 else None


def name_status(a, b):
    """[(상태, 경로)] — R이면 옛 경로와 새 경로 둘 다 담는다"""
    out = git("diff", "--no-ext-diff", "--no-textconv", "--name-status", "-M", a, b)
    rows = []
    for line in out.splitlines():
        parts = line.split("\t")
        st = parts[0][0]
        if st == "R":
            rows.append(("R", parts[1]))
            rows.append(("A", parts[2]))
        else:
            rows.append((st, parts[1]))
    return rows


def commit_name_status(c):
    out = git("diff-tree", "--no-commit-id", "--root", "-r", "-M", "--name-status", c)
    rows = []
    for line in out.splitlines():
        parts = line.split("\t")
        st = parts[0][0]
        if st == "R":
            rows.append(("R", parts[1]))
            rows.append(("A", parts[2]))
        else:
            rows.append((st, parts[1]))
    return rows


def diff_lines(a, b, path):
    """(지운 줄, 더한 줄). 앞의 -/+는 뗀다"""
    out = git("diff", "--no-ext-diff", "--no-textconv", "-U0", a, b, "--", path)
    removed, added = [], []
    for line in out.splitlines():
        if line.startswith("---") or line.startswith("+++"):
            continue
        if line.startswith("-"):
            removed.append(line[1:])
        elif line.startswith("+"):
            added.append(line[1:])
    return removed, added


def is_comment_or_blank(line):
    s = line.strip()
    return s == "" or s.startswith("//") or s.startswith("*") or s.startswith("import ")


# ── 층 목록 ───────────────────────────────────────────────────────────────

class Layer:
    def __init__(self, pr, head, base, body):
        self.pr, self.head, self.base, self.body = pr, head, base, body
        self.name = head.split("/")[-1]


def load_layers(folder, state):
    env = os.environ.get("SHIP_CHECK_LAYERS")
    rows = []
    if env:
        for line in Path(env).read_text().splitlines():
            if not line.strip():
                continue
            pr, head, base, body_file = line.split("\t")
            rows.append({"number": int(pr), "head": head, "base": base,
                         "body": Path(body_file).read_text(), "isDraft": False, "state": "OPEN"})
    else:
        p = subprocess.run(["gh", "pr", "list", "--state", state, "--limit", "200", "--json",
                            "number,headRefName,baseRefName,body,isDraft,state"], capture_output=True, text=True)
        if p.returncode != 0:
            raise RuntimeError("gh pr list: " + p.stderr.strip())
        for pr in json.loads(p.stdout):
            if pr["headRefName"].startswith("work/%s/" % folder):
                rows.append({"number": pr["number"], "head": "origin/" + pr["headRefName"],
                             "base": "origin/" + pr["baseRefName"], "body": pr["body"] or "",
                             "isDraft": pr["isDraft"], "state": pr["state"]})
    if not rows:
        return []
    # 아래 층부터 잇는다. 맨 아래 층의 base는 스택 밖(main)이다
    by_base = {r["base"]: r for r in rows}
    heads = {r["head"] for r in rows}
    bottoms = [r for r in rows if r["base"] not in heads]
    if len(bottoms) != 1:
        # 머지된 스택은 PR base가 모두 main으로 바뀐다. 그때는 브랜치가 서로의 조상인 순서로 잇는다
        ordered = sorted(rows, key=lambda r: int(git("rev-list", "--count", r["head"]).strip()))
        for lower, upper in zip(ordered, ordered[1:]):
            if not git_ok("merge-base", "--is-ancestor", lower["head"], upper["head"]):
                raise RuntimeError("스택 맨 아래 층을 하나로 정할 수 없다: %s" % [r["head"] for r in bottoms])
        return ordered
    ordered, cur = [], bottoms[0]
    while cur:
        ordered.append(cur)
        cur = by_base.get(cur["head"])
    if len(ordered) != len(rows):
        raise RuntimeError("층이 한 줄로 이어지지 않는다")
    return ordered


# ── 검사 ──────────────────────────────────────────────────────────────────

def check_commits(res, layer, base, head):
    """검사 2: 테스트 커밋 T가 채점 기준이고, 그 뒤 구현은 테스트를 고치지 않는다"""
    commits = git("rev-list", "--reverse", "%s..%s" % (base, head)).split()
    seen_test = False
    for c in commits:
        subject = git("log", "-1", "--format=%s", c).strip()
        short = c[:7]
        rows = commit_name_status(c)
        tests = [(st, p) for st, p in rows if is_test_path(p)]
        is_test = subject.startswith("test(")
        is_setup = is_test and "준비 고침" in subject
        if is_test and not seen_test:
            seen_test = True
            outside = [p for _, p in rows if not is_test_path(p)]
            if outside:
                res.add("FAIL", layer, "2", "%s 테스트 커밋이 테스트 밖 파일을 바꿨다: %s" % (short, ", ".join(outside)))
        if not is_test:
            changed = [p for st, p in tests if st in "MDR"]
            if changed:
                res.add("FAIL", layer, "2", "%s 구현 커밋(%s)이 있던 테스트 파일을 고쳤다: %s"
                        % (short, subject.split(":")[0], ", ".join(changed)))
            continue
        parent = c + "^"
        for st, p in tests:
            if st in "DR":
                res.add("FAIL", layer, "2", "%s 테스트 파일을 지우거나 옮겼다: %s" % (short, p))
                continue
            if st != "M":
                continue  # 새 파일은 ArchitectureRulesTest와 구현 전 실패(--red)가 본다
            read_code = py_code_lines if p.endswith(".py") else code_lines
            old_code = read_code(show(parent, p) or "")
            new_code = read_code(show(c, p) or "")
            # 판정 줄은 주석을 걷어 낸 코드에 그대로 남아 있어야 한다(/* */, 파이썬 문자열로 감싸 끄는 것도 잡힌다)
            lost = multiset_missing([l for l in old_code if JUDGMENT.search(l)], new_code)
            removed, added = diff_lines(parent, c, p)
            if p.endswith(".swift") or (p.endswith(".py") and not is_support(p)):
                pattern = NEUTRALIZE_SWIFT if p.endswith(".swift") else NEUTRALIZE_PY
                bad_added = [l.strip() for l in added if pattern.search(l)]
                if bad_added:
                    res.add("FAIL", layer, "2", "%s %s 에 판정을 끌 수 있는 줄을 더했다: %s" % (short, p, bad_added[0][:100]))
            elif p.endswith(".py"):
                pass  # 워커 공통 도우미는 서버 support처럼 판정 줄만 지킨다
            elif not p.startswith(SUPPORT):
                bad_added = [l.strip() for l in added if NEUTRALIZE.search(l)]
                shadow = support_static_names(c)
                for l in added:
                    d = METHOD_DECL.match(l)
                    if d and d.group(1) in shadow:
                        bad_added.append(l.strip() + "  ← 공통 도우미와 같은 이름이라 static import를 가린다")
                if bad_added:
                    res.add("FAIL", layer, "2", "%s %s 에 판정을 끌 수 있는 줄을 더했다: %s" % (short, p, bad_added[0][:100]))
            if lost:
                res.add("FAIL", layer, "2", "%s 판정 줄을 지우거나 고치거나 주석으로 감쌌다(%s): %s" % (short, p, lost[0][:80]))
                continue
            real_removed = [l for l in removed if not is_comment_or_blank(l)]
            if not real_removed:
                continue
            if is_setup:
                res.add("NOTE", layer, "2", "%s Changed setup: %s (지운 준비 줄 %d개)" % (short, p, len(real_removed)))
            else:
                res.add("FAIL", layer, "2", "%s 테스트 커밋이 있던 테스트 줄을 지웠다(%s): %s"
                        % (short, p, real_removed[0].strip()[:80]))
    return seen_test


METHOD_DECL = re.compile(r'^\s*(?:(?:private|protected|public|static|final)\s+)*[\w<>\[\],.? ]+\s+(\w+)\s*\(.*\)\s*\{?\s*$')
_support_cache = {}


def support_static_names(commit):
    """공통 도우미의 public static 메서드 이름. 테스트 파일이 같은 이름을 만들면 static import가 가려진다"""
    if commit not in _support_cache:
        names = set()
        for p in (git("ls-tree", "-r", "--name-only", commit, SUPPORT, check=False) or "").splitlines():
            for m in re.finditer(r'public\s+static\s+[\w<>\[\],.? ]+\s+(\w+)\s*\(', show(commit, p) or ""):
                names.add(m.group(1))
        _support_cache[commit] = names
    return _support_cache[commit]


def code_lines(java):
    """주석을 걷어 낸 코드 줄(앞뒤 공백 정리). 문자열·텍스트 블록 안의 // 와 /* 는 주석으로 보지 않는다"""
    out, buf, i, n = [], [], 0, len(java)
    state = "code"
    while i < n:
        ch, nxt = java[i], java[i + 1] if i + 1 < n else ""
        if state == "code":
            if java.startswith('"""', i):
                state = "block"
                buf.append('"""')
                i += 3
                continue
            if ch == '"':
                state = "str"
            elif ch == "'":
                state = "chr"
            elif ch == "/" and nxt == "/":
                state = "line"
                i += 2
                continue
            elif ch == "/" and nxt == "*":
                state = "comment"
                i += 2
                continue
            buf.append(ch)
        elif state == "str" or state == "chr":
            buf.append(ch)
            if ch == "\\":
                buf.append(nxt)
                i += 2
                continue
            if (state == "str" and ch == '"') or (state == "chr" and ch == "'") or ch == "\n":
                state = "code"
        elif state == "block":
            if java.startswith('"""', i):
                buf.append('"""')
                state = "code"
                i += 3
                continue
            buf.append(ch)
        elif state == "line":
            if ch == "\n":
                buf.append(ch)
                state = "code"
        elif state == "comment":
            if ch == "*" and nxt == "/":
                state = "code"
                i += 2
                continue
            if ch == "\n":
                buf.append(ch)
        i += 1
    for line in "".join(buf).splitlines():
        s = " ".join(line.split())
        if s:
            out.append(s)
    return out


def py_code_lines(source):
    """주석(#)을 걷어 낸 파이썬 코드 줄(낱말 사이 공백 하나). 여러 줄 문자열은 한 줄로 친다.
    그래서 판정 줄을 주석이나 세 따옴표 문자열로 감싸면 그 줄이 사라진 것으로 잡힌다. 읽지 못하면 줄 그대로"""
    import io
    import tokenize
    skip = {tokenize.COMMENT, tokenize.NL, tokenize.NEWLINE, tokenize.INDENT, tokenize.DEDENT,
            tokenize.ENCODING, tokenize.ENDMARKER}
    rows = {}
    try:
        for tok in tokenize.generate_tokens(io.StringIO(source).readline):
            if tok.type not in skip:
                rows.setdefault(tok.start[0], []).append(tok.string)
    except (tokenize.TokenError, IndentationError, SyntaxError):
        return [" ".join(l.split()) for l in source.splitlines() if l.strip()]
    return [" ".join(" ".join(rows[n]).split()) for n in sorted(rows)]


def multiset_missing(needed, have):
    pool = {}
    for l in have:
        pool[l] = pool.get(l, 0) + 1
    missing = []
    for l in needed:
        if pool.get(l, 0) > 0:
            pool[l] -= 1
        else:
            missing.append(l)
    return missing


def allowed_path(path, folder, bottom):
    """검사 3·4: 허용 목록. (허용, NOTE 여부)"""
    if path in SCORING_FILES:
        return False, False
    own = "docs/work/%s/" % folder
    if path.startswith(own):
        rest = path[len(own):]
        if rest == "report.md":
            return True, False
        return (bottom and rest in ("intent.md", "spec.md", "plan.md")), False
    if path.startswith("docs/work/") and not path == "docs/work/README.md":
        return False, False
    for pat in NOTE_PATHS:
        if re.match(pat, path):
            return True, True
    if path.startswith("server/src/main/") or path.startswith("server/src/test/java/") or path.startswith("docs/"):
        return True, False
    if path == BUILD_FILE:
        return True, False  # 내용은 check_build_file이 본다
    if path.startswith("ios/"):
        return True, False  # Package.swift·project.pbxproj의 의존성은 check_ios_dependencies가 본다
    if WORKER_ALLOWED.match(path):
        return True, False
    return False, False


def spec_dependencies(spec_text):
    """spec의 `Dependencies:` 줄에 적은 group:artifact들"""
    deps = set()
    for line in spec_text.splitlines():
        m = re.match(r'^\s*[-*]?\s*\**Dependencies\**\s*:(.*)$', line)
        if m:
            deps.update(re.findall(r'([A-Za-z0-9_.\-]+:[A-Za-z0-9_.\-]+)', m.group(1)))
    return deps


def spec_dependency_text(spec_text):
    """spec의 `Dependencies:` 줄들의 글(Swift 패키지는 저장소 주소나 `owner/repo`로 적는다)"""
    out = []
    for line in spec_text.splitlines():
        m = re.match(r'^\s*[-*]?\s*\**Dependencies\**\s*:(.*)$', line)
        if m:
            out.append(m.group(1))
    return " ".join(out)


def swift_package_listed(url, listed_text):
    """원격 Swift 패키지 url이 Dependencies 글에 있나. `owner/repo`(대소문자 무시, .git 무시)로 맞춘다"""
    parts = [x for x in re.sub(r'\.git$', '', url.strip().rstrip("/")).split("/") if x]
    if len(parts) < 2:
        return False
    ident = ("%s/%s" % (parts[-2], parts[-1])).lower()
    found = {("%s/%s" % (a, b)).lower() for a, b in
             re.findall(r'([A-Za-z0-9_.\-]+)/([A-Za-z0-9_.\-]+?)(?:\.git)?(?=[\s,;)`]|$)', listed_text)}
    return ident in found


def check_ios_dependencies(res, layer, base, head, path, spec_text):
    """검사 3: ios의 원격 패키지는 로컬 패키지 Package.swift에만, spec Dependencies에 적은 것만"""
    _, added = diff_lines(base, head, path)
    if PACKAGE_SWIFT.match(path):
        listed = spec_dependency_text(spec_text)
        # swift-format이 긴 줄을 감쌀 수 있어, 더한 줄을 이어 붙인 글에서 .package( 마다 읽는다
        text = "\n".join(l for l in added if not l.strip().startswith("//"))
        for start in [m.start() for m in re.finditer(r'\.package\(', text)]:
            m = SWIFT_DEP_LINE.match(text, start)
            if not m:
                res.add("FAIL", layer, "3", "Package.swift의 .package( 를 읽을 수 없다(첫 인자가 url: 또는 path:가 아니다): %s"
                        % " ".join(text[start:start + 80].split()))
            elif m.group(1) == "path":
                res.add("NOTE", layer, "3", "Package.swift에 로컬 패키지를 이었다: %s" % m.group(2))
            elif swift_package_listed(m.group(2), listed):
                res.add("NOTE", layer, "3", "spec Dependencies에 적힌 Swift 패키지를 더했다: %s" % m.group(2))
            else:
                res.add("FAIL", layer, "3", "spec Dependencies에 없는 Swift 패키지: %s" % m.group(2))
    elif path.endswith(".pbxproj"):
        for l in added:
            if "XCRemoteSwiftPackageReference" in l:
                res.add("FAIL", layer, "3", "앱 프로젝트에 원격 Swift 패키지를 붙였다(로컬 패키지 Package.swift에만 둔다): %s"
                        % path)
                break


def check_paths(res, layer, folder, base, head, bottom, spec_text, main_ref="main"):
    rows = name_status(base, head)
    for st, p in rows:
        ok, note = allowed_path(p, folder, bottom)
        if p in SCORING_FILES and st != "D" and not git_ok("cat-file", "-e", "%s:%s" % (main_ref, p)):
            # main에 아직 없는 채점 파일은 그 도메인의 첫 폴더가 만든다(워커 conftest.py 등). 사람이 보게 남긴다
            res.add("NOTE", layer, "3", "main에 없던 채점 파일을 만들었다(%s): %s" % (st, p))
        elif not ok:
            res.add("FAIL", layer, "3", "고칠 수 없는 곳을 바꿨다(%s): %s" % (st, p))
        elif note:
            res.add("NOTE", layer, "3", "지침 파일을 바꿨다(%s): %s" % (st, p))
        if p == WORKER_PYPROJECT and st in "AM":
            check_pyproject(res, layer, base, head, spec_text)
        if is_support(p):
            if st in "DR":
                res.add("FAIL", layer, "3", "공통 도우미를 지우거나 옮겼다: %s" % p)
            elif st == "M":
                removed, _ = diff_lines(base, head, p)
                real = [l for l in removed if not is_comment_or_blank(l)]
                if real and not git_ok("cat-file", "-e", "%s:%s" % (main_ref, p)):
                    # main에 없는 도우미는 이 스택이 만든 것이다. 옛 테스트가 기대지 않으니 고쳐도 되고, 사람이 보게 남긴다
                    res.add("NOTE", layer, "3", "이 스택이 만든 공통 도우미를 고쳤다(%s): %s" % (p, real[0].strip()[:80]))
                elif real:
                    res.add("FAIL", layer, "3", "공통 도우미의 있던 코드를 바꿨다(%s): %s" % (p, real[0].strip()[:80]))
                else:
                    res.add("NOTE", layer, "3", "공통 도우미에 더했다: %s" % p)
            else:
                res.add("NOTE", layer, "3", "공통 도우미를 새로 만들었다: %s" % p)
        if p == BUILD_FILE and st == "M":
            check_build_file(res, layer, base, head, spec_text)
        if p.startswith("ios/") and st in "AM" and (PACKAGE_SWIFT.match(p) or p.endswith(".pbxproj")):
            check_ios_dependencies(res, layer, base, head, p, spec_text)
    return rows


def check_build_file(res, layer, base, head, spec_text):
    removed, added = diff_lines(base, head, BUILD_FILE)
    listed = spec_dependencies(spec_text)
    for l in removed:
        if l.strip():
            res.add("FAIL", layer, "3", "build.gradle.kts의 있던 줄을 바꿨다: %s" % l.strip()[:80])
    for l in added:
        if not l.strip() or l.strip().startswith("//"):
            continue
        m = DEP_LINE.match(l)
        if not m:
            res.add("FAIL", layer, "3", "build.gradle.kts에 의존성이 아닌 줄을 더했다: %s" % l.strip()[:80])
            continue
        coord = "%s:%s" % (m.group(2), m.group(3))
        if coord in listed:
            res.add("NOTE", layer, "3", "spec Dependencies에 적힌 의존성을 더했다: %s" % coord)
        else:
            res.add("FAIL", layer, "3", "spec Dependencies에 없는 의존성: %s" % coord)


def py_package(requirement):
    """`psycopg[binary]>=3.2` → `psycopg`. 이름은 PEP 503처럼 소문자, `_`·`.`은 `-`로"""
    m = re.match(r'\s*([A-Za-z0-9][A-Za-z0-9._\-]*)', requirement)
    return re.sub(r'[-_.]+', '-', m.group(1)).lower() if m else None


def pyproject_dependencies(text):
    """[project] dependencies와 [dependency-groups]의 패키지 이름 집합. Python 3.9에 tomllib이 없어 줄로 읽는다.
    배열은 `이름 = [` 로 시작해 `]` 로 끝나는 줄들이다(uv가 쓰는 모양)."""
    names, table, in_array = set(), None, False
    for raw in (text or "").splitlines():
        # 따옴표 밖의 # 뒤는 주석이다
        line = re.sub(r'("[^"]*"|\'[^\']*\')|#.*$', lambda m: m.group(1) or "", raw).strip()
        if not in_array:
            h = re.match(r'^\[([^\[\]]+)\]$', line)
            if h:
                table = h.group(1).strip()
                continue
            a = re.match(r'^([A-Za-z0-9_\-"]+)\s*=\s*\[(.*)$', line)
            if not a:
                continue
            key = a.group(1).strip('"')
            if not ((table == "project" and key == "dependencies") or table == "dependency-groups"):
                continue
            in_array, line = True, a.group(2)
        for s in re.findall(r'"([^"]+)"|\'([^\']+)\'', line):
            name = py_package(s[0] or s[1])
            if name:
                names.add(name)
        if "]" in re.sub(r'"[^"]*"|\'[^\']*\'', '', line):
            in_array = False
    return names


def spec_py_packages(spec_text):
    """spec `Dependencies:` 줄에 백틱으로 적은 파이썬 패키지. 괄호 안(비교한 대안)은 치지 않는다"""
    text = re.sub(r'\([^)]*\)', '', spec_dependency_text(spec_text))
    return {n for n in (py_package(x) for x in re.findall(r'`([^`]+)`', text)) if n}


def check_pyproject(res, layer, base, head, spec_text):
    """검사 3: worker/pyproject.toml에 더한 의존성은 spec Dependencies에 적은 것만. 설정(ruff·pytest) 줄은 자유"""
    before = pyproject_dependencies(show(base, WORKER_PYPROJECT))
    after = pyproject_dependencies(show(head, WORKER_PYPROJECT))
    listed = spec_py_packages(spec_text)
    for name in sorted(after - before):
        if name in listed:
            res.add("NOTE", layer, "3", "spec Dependencies에 적힌 파이썬 패키지를 더했다: %s" % name)
        else:
            res.add("FAIL", layer, "3", "spec Dependencies에 없는 파이썬 패키지: %s" % name)
    for name in sorted(before - after):
        res.add("NOTE", layer, "3", "파이썬 패키지를 뺐다: %s" % name)


def migration_version(path):
    m = re.match(r'.*/V(\d+)__', path)
    return int(m.group(1)) if m else None


def max_migration(ref):
    out = git("ls-tree", "--name-only", ref, MIGRATIONS, check=False)
    vs = [migration_version(p) for p in out.splitlines()]
    return max([v for v in vs if v is not None] or [0])


def check_migrations(res, layer, rows, head, main_ref):
    main_max = max_migration(main_ref)
    for st, p in rows:
        if not p.startswith(MIGRATIONS):
            continue
        if st in "MDR":
            res.add("FAIL", layer, "5", "있던 마이그레이션을 바꿨다(%s): %s" % (st, p))
            continue
        v = migration_version(p)
        if v is None:
            res.add("FAIL", layer, "5", "마이그레이션 이름이 V<번호>__ 꼴이 아니다: %s" % p)
        elif v <= main_max and not git_ok("cat-file", "-e", "%s:%s" % (main_ref, p)):
            res.add("FAIL", layer, "5", "번호가 main의 마지막(V%d)보다 크지 않다: %s (rebase 뒤 번호를 올린다)" % (main_max, p))
        body = show(head, p) or ""
        code = "\n".join(l.split("--")[0] for l in body.splitlines())
        m = MIGRATION_DANGER.search(code)
        if m:
            res.add("FAIL", layer, "5", "새 마이그레이션이 있던 것을 지우거나 바꾼다(%s): %s" % (m.group(0), p))


REVIEW_BULLETS = [
    re.compile(r'^- Reversible:'),
    re.compile(r'^- Risk decisions:'),
    re.compile(r'^- Changed expectations:'),
    re.compile(r'^- Unfixed high:'),
]


def check_body(res, layer, body):
    """검사 6: Review focus는 정해진 불릿만. 고치지 않은 높음과 기대값 변경이 none이다"""
    body = re.sub(r'<!--.*?-->', '', body, flags=re.S)
    m = re.search(r'^## Review focus\s*$(.*?)(?=^## |\Z)', body, flags=re.M | re.S)
    if not m:
        res.add("FAIL", layer, "6", "PR 본문에 ## Review focus 절이 없다")
        return
    seen = set()
    for raw in m.group(1).splitlines():
        line = raw.rstrip()
        if not line.strip():
            continue
        if re.match(r'^\s+[-*]?\s*Changed setup:', line) or line.startswith("Changed setup:"):
            continue
        hit = [i for i, pat in enumerate(REVIEW_BULLETS) if pat.match(line)]
        if not hit:
            res.add("FAIL", layer, "6", "Review focus에 정해지지 않은 줄(고치지 않은 높음으로 본다): %s" % line.strip()[:100])
            continue
        seen.add(hit[0])
        if hit[0] == 2 and not re.match(r'^- Changed expectations:\s*none\s*$', line):
            res.add("FAIL", layer, "6", "Changed expectations가 none이 아니다: %s" % line[:100])
        if hit[0] == 3 and not re.match(r'^- Unfixed high:\s*none\s*$', line):
            res.add("FAIL", layer, "6", "고치지 않은 높음: %s" % line[:100])
    for i, label in [(2, "Changed expectations"), (3, "Unfixed high")]:
        if i not in seen:
            res.add("FAIL", layer, "6", "Review focus에 `- %s:` 줄이 없다" % label)


def check_report(res, top, folder):
    """검사 6의 나머지: report.md Risk decisions의 High + kept"""
    text = show(top, "docs/work/%s/report.md" % folder)
    if text is None:
        res.add("NOTE", "stack", "6", "report.md가 없다")
        return
    m = re.search(r'^## Risk decisions\s*$(.*?)(?=^## |\Z)', text, flags=re.M | re.S)
    if not m:
        return
    rows = [l for l in m.group(1).splitlines() if l.strip().startswith("|")]
    if not rows:
        return
    header = [c.strip().lower() for c in rows[0].strip().strip("|").split("|")]
    if "severity" not in header or "decision" not in header:
        res.add("NOTE", "stack", "6", "Risk decisions 표에 Severity 칸이 없다(옛 형식). 높음+kept를 기계로 볼 수 없다")
        return
    si, di = header.index("severity"), header.index("decision")
    for r in rows[2:]:
        cells = [c.strip() for c in r.strip().strip("|").split("|")]
        if len(cells) <= max(si, di):
            continue
        if cells[si].lower() in ("high", "높음") and "kept" in cells[di].lower():
            res.add("FAIL", "stack", "6", "고치지 않고 둔 높음: %s" % " | ".join(cells)[:120])


def verify_ids(spec_text):
    m = re.search(r'^## Verify\s*$(.*?)(?=^## |\Z)', spec_text, flags=re.M | re.S)
    if not m:
        return []
    ids = []
    for line in m.group(1).splitlines():
        v = VERIFY_LINE.match(line)
        if v and int(v.group(1)) not in ids:
            ids.append(int(v.group(1)))
    return ids


def test_classes(paths):
    """바뀐 테스트 파일 → JUnit classname. Java는 패키지까지 붙인 클래스, Swift는 파일 이름 = 스위트 이름"""
    out = set()
    for p in paths:
        if p.startswith("server/src/test/java/") and p.endswith(".java"):
            out.add(p[len("server/src/test/java/"):-5].replace("/", "."))
        m = IOS_SUITE_FILE.match(p)
        if m:
            out.add(m.group(1))
        if p.startswith(WORKER_TEST_ROOT) and p.endswith(".py"):
            # pytest JUnit의 classname은 worker/ 기준 모듈 이름이다(tests.test_jobs, 클래스 안이면 tests.test_jobs.TestX)
            out.add(p[len("worker/"):-3].replace("/", "."))
    return out


def in_classes(cls, classes):
    """JUnit classname이 바뀐 테스트 클래스(또는 파이썬 모듈 안의 클래스)인가"""
    return cls in classes or any(cls.startswith(c + ".") for c in classes if c.startswith("tests."))


def read_junit(junit_dir):
    """{(classname, name): 상태} 상태는 passed/failed/skipped"""
    cases = {}
    for f in Path(junit_dir).rglob("TEST-*.xml"):
        root = ET.parse(f).getroot()
        for tc in root.iter("testcase"):
            if tc.find("failure") is not None or tc.find("error") is not None:
                status = "failed"
            elif tc.find("skipped") is not None:
                status = "skipped"
            else:
                status = "passed"
            cases[((tc.get("classname") or "").split("$")[0], tc.get("name"))] = status
    return cases


def names_for(vid, names):
    """이름 첫머리에 V<vid>가 있는 테스트 이름들(규칙은 test_names.verify_ids)"""
    return [n for n in names if vid in test_names.verify_ids(n)]


def check_verify(res, ids, cases, classes):
    mine = {name: st for (cls, name), st in cases.items() if in_classes(cls, classes)}
    missing = 0
    for vid in ids:
        hits = names_for(vid, mine)
        if not hits:
            missing += 1
            res.add("FAIL", "stack", "V", "V%d 를 확인하는 테스트가 실행되지 않았다(이 스택이 바꾼 테스트 클래스에서)" % vid)
            continue
        bad = [h for h in hits if mine[h] != "passed"]
        if bad:
            missing += 1
            res.add("FAIL", "stack", "V", "V%d 테스트가 %s: %s" % (vid, mine[bad[0]], bad[0][:80]))
    res.add("PASS" if missing == 0 else "NOTE", "stack", "V",
            "Verify %d개 중 %d개가 실행·통과됐다(JUnit 결과)" % (len(ids), len(ids) - missing))


def check_verify_source(res, ids, base, top):
    """JUnit 결과가 없을 때: 더한 @DisplayName·@Test("…") 문자열에서만 찾는다(실행 여부는 모른다)"""
    names = []
    for root, read in [("server/src/test", test_names.display_name), ("ios", test_names.swift_test_name),
                       (WORKER_TEST_ROOT, test_names.pytest_display_name)]:
        _, added = diff_lines(base, top, root)
        names += [n for n in map(read, test_names.join_wrapped(added)) if n is not None]
    for vid in ids:
        if not names_for(vid, names):
            res.add("FAIL", "stack", "V", "V%d 가 더한 @DisplayName·@Test(\"…\")·@pytest.mark.display에 없다" % vid)
    res.add("NOTE", "stack", "V", "JUnit 결과 없이 소스만 봤다. 실행·통과는 확인하지 않았다(--junit)")


# (워크플로, 아티팩트, 그 결과가 있어야 하는 경로). 바뀐 경로가 없는 쪽은 잡이 건너뛰어 아티팩트가 없다
JUNIT_SOURCES = [("server-ci.yml", "server-test-results", "server/"), ("ios-ci.yml", "ios-junit", "ios/"),
                 ("worker-ci.yml", "worker-test-results", "worker/")]


def junit_layer(layer_paths, prefix):
    """prefix 쪽 결과를 받을 층의 브랜치. 그쪽을 마지막으로 바꾼 층이다.

    CI는 그 층 diff가 건드린 쪽의 테스트만 돌린다. 그 위 층들은 prefix 아래를 바꾸지 않았으니
    마지막으로 바꾼 층의 prefix 아래 코드는 맨 위 층과 같다. 아무 층도 안 바꿨으면 맨 위 층이다.
    """
    touched = [head for head, paths in layer_paths if any(p.startswith(prefix) for p in paths)]
    return touched[-1] if touched else layer_paths[-1][0]


def download_junit(layer_paths, paths):
    """쪽마다 그쪽을 마지막으로 바꾼 층의 CI 결과를 받는다. 이 스택이 바꾼 쪽(server/·ios/·worker/)의 결과는 반드시 있어야 한다.

    layer_paths: 아래 층부터 [(층 브랜치, 그 층이 바꾼 경로 집합)]
    """
    d = tempfile.mkdtemp(prefix="ship-junit-")
    got = 0
    for workflow, artifact, prefix in JUNIT_SOURCES:
        needed = any(p.startswith(prefix) for p in paths)
        layer = junit_layer(layer_paths, prefix)
        branch = layer.replace("origin/", "", 1)
        head_sha = git("rev-parse", layer).strip()
        p = subprocess.run(["gh", "run", "list", "--workflow", workflow, "--branch", branch, "--limit", "1",
                            "--json", "databaseId,headSha,conclusion"], capture_output=True, text=True)
        runs = json.loads(p.stdout or "[]")
        if not runs or runs[0]["headSha"] != head_sha:
            if needed:
                raise RuntimeError("%s 층 커밋(%s)의 %s 실행이 없다" % (branch, head_sha[:7], workflow))
            continue
        p = subprocess.run(["gh", "run", "download", str(runs[0]["databaseId"]), "-n", artifact,
                            "-D", str(Path(d) / artifact)], capture_output=True, text=True)
        if p.returncode != 0:
            if needed:
                raise RuntimeError("%s 테스트 결과(%s) 받기 실패: %s" % (workflow, artifact, p.stderr.strip()))
            continue
        got += 1
    if not got:
        raise RuntimeError("받은 테스트 결과가 없다(server-ci·ios-ci·worker-ci)")
    return d


def pr_checks(pr, required):
    cmd = ["gh", "pr", "checks", str(pr), "--json", "name,bucket"]
    if required:
        cmd.append("--required")
    p = subprocess.run(cmd, capture_output=True, text=True)
    try:
        return json.loads(p.stdout or "[]")
    except ValueError:
        return []


def check_ci(res, layer, pr):
    # 비공개 무료 저장소는 필수 검사를 정할 수 없다(브랜치 보호가 막힘). 그때는 PR에서 돈 검사 전부를 본다.
    checks = pr_checks(pr, required=True)
    kind = "필수 검사"
    if not checks:
        checks = pr_checks(pr, required=False)
        kind = "검사(필수 설정 없음, 전부)"
    if not checks:
        res.add("FAIL", layer, "1", "검사 결과가 없다")
        return
    bad = [c["name"] for c in checks if c["bucket"] not in ("pass", "skipping")]
    if bad:
        res.add("FAIL", layer, "1", "%s가 초록이 아니다: %s" % (kind, ", ".join(bad)))
    elif all(c["bucket"] == "skipping" for c in checks):
        res.add("FAIL", layer, "1", "%s가 모두 건너뜀이다" % kind)


def mentions_verify(vid, text):
    """글에 V<번호>가 있나. 뒤에 한글 조사가 붙어도(`V59는`) 찾고, 더 긴 번호(`V590`)나 낱말 속(`XV59`)은 뺀다"""
    return re.search(r'(?<![A-Za-z0-9])V%s(?!\d)' % vid, text) is not None


def red_check(res, layer, test_commit, report_text):
    """구현 전 실패 확인: T(아래 층 코드 + 이 층 테스트)에서 새 테스트가 실패해야 한다"""
    here = Path(__file__).resolve().parent
    script = here / "red_check.py"
    if not script.exists():
        script = Path("scripts/red_check.py")
    p = subprocess.run([sys.executable, "-I", str(script), test_commit, "--json"], capture_output=True, text=True)
    if p.returncode == 2:
        res.add("FAIL", layer, "red", "구현 전 실행이 안 됐다: %s" % (p.stderr.strip().splitlines() or ["?"])[-1])
        return
    data = json.loads(p.stdout)
    not_tested = report_section(report_text, "Not tested")
    for name in data["green"]:
        if explained_green(name, not_tested):
            res.add("NOTE", layer, "red", "구현 전에도 통과(report Not tested에 이유 있음): %s" % name[:80])
        else:
            res.add("FAIL", layer, "red", "구현 전에도 통과하는 테스트(아무것도 확인하지 않을 수 있다): %s" % name[:80])
    for name in data.get("unknown", []):
        res.add("NOTE", layer, "red", "판정 못 함(Verify 번호가 없고 결과에서 이름을 못 찾음): %s" % name[:80])
    res.add("NOTE", layer, "red", "구현 전 실패 %d개, 통과 %d개" % (len(data["red"]), len(data["green"])))


def explained_green(name, not_tested):
    """구현 전에도 통과한 테스트의 이유가 report Not tested에 있나. 이름 첫머리의 Verify 번호(여럿이면 하나라도)로 찾는다.
    이름 속 번호 뒤에 한글이 붙어도(`V12는`) 번호를 읽는다(test_names.verify_ids)."""
    vids = test_names.verify_ids(name)
    if not vids:
        m = re.search(r'(?<![A-Za-z0-9])V(\d+)(?!\d)', name)
        vids = {int(m.group(1))} if m else set()
    return any(mentions_verify(str(v), not_tested) for v in vids)


def report_section(text, title):
    if not text:
        return ""
    m = re.search(r'^## %s\s*$(.*?)(?=^## |\Z)' % re.escape(title), text, flags=re.M | re.S)
    return m.group(1) if m else ""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--junit", help="JUnit XML 폴더, 또는 auto(쪽마다 그쪽을 마지막으로 바꾼 층의 CI 결과를 받는다)")
    ap.add_argument("--red", action="store_true", help="층마다 구현 전 실패를 돌려 본다(Docker, 층마다 1~2분)")
    ap.add_argument("--state", default="open", choices=["open", "all"])
    ap.add_argument("--skip-ci", action="store_true")
    ap.add_argument("--main", default="origin/main")
    a = ap.parse_args()

    if not FOLDER_RE.fullmatch(a.folder):
        print("폴더 이름이 <YYYY-MM-DD>-<도메인>-<이름> 꼴이 아니다", file=sys.stderr)
        return 2
    res = Result()
    try:
        layers = load_layers(a.folder, a.state)
        if not layers:
            print("work/%s/* PR이 없다" % a.folder, file=sys.stderr)
            return 2
        top = layers[-1]["head"]
        # 기준 spec은 맨 아래 docs 층의 것이다. 위 층이 spec을 고치면 검사 3이 막는다
        spec_text = show(layers[0]["head"], "docs/work/%s/spec.md" % a.folder) or ""
        ids = verify_ids(spec_text)
        if not ids:
            print("spec Verify에 V<번호> 줄이 없다(옛 형식). 사람에게 넘긴다", file=sys.stderr)
            return 2
        report_text = show(top, "docs/work/%s/report.md" % a.folder)

        stack_base = git("merge-base", a.main, layers[0]["head"]).strip()
        if a.state == "open" and stack_base != git("rev-parse", a.main).strip():
            res.add("FAIL", "stack", "0", "스택이 최신 main 위에 있지 않다: gh stack rebase → push → 다시 검사")

        all_paths = set()
        layer_paths = []
        for i, L in enumerate(layers):
            name = "#%d(%s)" % (L["number"], L["head"].split("/")[-1])
            base = stack_base if i == 0 else layers[i - 1]["head"]
            head = L["head"]
            if not git_ok("merge-base", "--is-ancestor", base, head):
                res.add("FAIL", name, "0", "아래 층 위에 있지 않다(rebase 필요)")
                continue
            if L.get("isDraft"):
                res.add("FAIL", name, "0", "초안 PR이다")
            if not a.skip_ci:
                check_ci(res, name, L["number"])
            has_test = check_commits(res, name, base, head)
            rows = check_paths(res, name, a.folder, base, head, i == 0, spec_text, a.main)
            check_migrations(res, name, rows, head, a.main)
            if i > 0:  # 맨 아래 docs 층 본문은 intent·spec·plan 요약이다(/build 4)
                check_body(res, name, L["body"])
            all_paths.update(p for _, p in rows)
            layer_paths.append((head, {p for _, p in rows}))
            if a.red and has_test:
                commits = git("rev-list", "--reverse", "%s..%s" % (base, head)).split()
                t = next(c for c in commits if git("log", "-1", "--format=%s", c).startswith("test("))
                red_check(res, name, t, report_text)

        check_report(res, top, a.folder)
        if a.junit:
            junit_dir = download_junit(layer_paths or [(top, set())], all_paths) if a.junit == "auto" else a.junit
            check_verify(res, ids, read_junit(junit_dir), test_classes(all_paths))
        else:
            check_verify_source(res, ids, stack_base, top)
    except RuntimeError as e:
        print(str(e), file=sys.stderr)
        return 2

    fails = [l for l in res.lines if l[0] == "FAIL"]
    notes = [l for l in res.lines if l[0] == "NOTE"]
    print("\n요약: 층 %d개, FAIL %d, NOTE %d → %s" % (len(layers), len(fails), len(notes),
                                                  "머지하지 않는다" if fails else "머지해도 된다"))
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
