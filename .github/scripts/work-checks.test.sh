#!/usr/bin/env bash
# work-index.py, plan-check.py, plan-first.sh, acceptance-lock.sh 시험 (ADR 0024, WF-03~07).
# 임시 git 저장소에 작은 작업 폴더와 인수 테스트를 만들어 경우마다 결과를 본다.
# 실행: bash .github/scripts/work-checks.test.sh (저장소 루트에서). server-ci가 검사 전에 main 것을 돌린다.
set -u
scripts=$(cd "$(dirname "$0")" && pwd)
fail=0
ok() { echo "통과: $1"; }
no() { echo "실패: $1"; fail=1; }
expect() { # 이름, 기대 종료 코드, 명령...
  local name="$1" want="$2"; shift 2
  "$@" >/dev/null 2>&1; local got=$?
  [ "$got" -eq "$want" ] && ok "$name" || no "$name (종료 $got, 기대 $want)"
}

repo=$(mktemp -d); trap 'rm -rf "$repo"' EXIT
cd "$repo" && git init -q && git config user.email t@t && git config user.name t
A=server/src/test/java/com/chaekmeokja/acceptance
mkdir -p docs/work docs/common "$A/x"
printf '## 에러 코드\n\n| 상태 | code |\n| --- | --- |\n| 404 | `NOT_FOUND` | 없음 |\n' > docs/common/conventions.md
spec() { # 폴더, 선언, 표에 둘 ID들
  mkdir -p "docs/work/$1"
  { printf '%s\n\n## 요구사항\n\n| ID | 완료 기준 |\n| --- | --- |\n' "$2"; for i in $3; do printf '| %s | 기준 |\n' "$i"; done; } > "docs/work/$1/spec.md"
}

# --- work-index ---
spec 2026-01-01-x '새로: X-01, X-02, P-X-01' "X-01 X-02 P-X-01"
expect "색인: 정상 선언" 0 python3 -I "$scripts/work-index.py" .
spec 2026-02-01-y '바꿈: X-01 (이전: 2026-01-01-x)' "X-01"
[ "$(python3 -I "$scripts/work-index.py" . --id X-01)" = "docs/work/2026-02-01-y/spec.md" ] && ok "색인: 바꿈은 늦은 폴더가 최신" || no "색인: 바꿈은 늦은 폴더가 최신"
spec 2026-03-01-z '새로: X-02' "X-02"
expect "색인: 같은 ID를 두 번 새로 → 실패" 1 python3 -I "$scripts/work-index.py" .
spec 2026-03-01-z '결번: X-02' "X-02"; spec 2026-04-01-w '새로: X-02' "X-02"
expect "색인: 결번 ID 재사용 → 실패" 1 python3 -I "$scripts/work-index.py" .
rm -rf docs/work/2026-03-01-z docs/work/2026-04-01-w
spec 2026-05-01-v '바꿈: Y-09' "Y-09"
expect "색인: 앞에 없는 ID를 바꿈 → 실패" 1 python3 -I "$scripts/work-index.py" .
rm -rf docs/work/2026-02-01-y docs/work/2026-05-01-v
spec 2026-06-01-r '새로: R-01~03' "R-01 R-02 R-03"
[ "$(python3 -I "$scripts/work-index.py" . --id R-02)" = "docs/work/2026-06-01-r/spec.md" ] && ok "색인: 범위 R-01~03" || no "색인: 범위 R-01~03"
spec 2026-06-01-r '새로: R-01~02' "R-01 R-02 R-03"
expect "색인: 표에만 있고 선언에 없는 ID → 실패" 1 python3 -I "$scripts/work-index.py" .
rm -rf docs/work/2026-06-01-r
mkdir -p docs/work/2026-07-01-i && echo "# Intent" > docs/work/2026-07-01-i/intent.md
expect "색인: intent만 있는 폴더(spec 층 전) → 통과" 0 python3 -I "$scripts/work-index.py" .
rm -rf docs/work/2026-07-01-i

# --- plan-check ---
test_class() { printf 'class %s {\n  @DisplayName("%s")\n  void t() { expectError(r, 404, "%s"); }\n}\n' "$1" "$2" "$3" > "$A/x/$1.java"; }
plan() { printf '# Plan\n\n## 증명\n\n| ID | 상황 → 기대 | 테스트 |\n| --- | --- | --- |\n%s\n' "$1" > docs/work/2026-01-01-x/plan.md; }
test_class X01Test "X-01 정상 → 200" NOT_FOUND
test_class X02Test "X-02 없음 → 404" NOT_FOUND
plan $'| X-01 | a | X01Test |\n| X-02 | b | X02Test |'
expect "증명: 맞음" 0 python3 -I "$scripts/plan-check.py" .
plan $'| X-01 | a | X01Test |'
expect "증명: spec ID 빠짐 → 실패" 1 python3 -I "$scripts/plan-check.py" .
plan $'| X-01 | a | X01Test |\n| X-02 | b | NoSuchTest |'
expect "증명: 없는 테스트 클래스 → 실패" 1 python3 -I "$scripts/plan-check.py" .
plan $'| X-01 | a | X01Test |\n| X-02 | b | X01Test |'
expect "증명: 지정 클래스에 그 ID의 @DisplayName 없음 → 실패" 1 python3 -I "$scripts/plan-check.py" .
plan $'| X-01 | a | X01Test |\n| X-02 | b | X02Test |'
test_class X03Test "X-01 덤 → 200" NOT_FOUND
expect "증명: 표 밖의 인수 테스트 클래스 → 실패" 1 python3 -I "$scripts/plan-check.py" .
rm -f "$A/x/X03Test.java"
test_class X02Test "X-02 없음 → 404" NO_SUCH_CODE
expect "증명: 표에 없는 에러 코드 → 실패" 1 python3 -I "$scripts/plan-check.py" .
rm -f "$A/x/"*.java
plan $'| X-01 | a | P01Test |\n| X-02 | b | P02Test |'
expect "증명: 빌드 전(클래스 하나도 없음) → 통과" 0 python3 -I "$scripts/plan-check.py" .
printf '# Plan\n\n아직 계획이 없다.\n' > docs/work/2026-01-01-x/plan.md
test_class X02Test "Z-09 없는 ID" NOT_FOUND
expect "증명: 표에 없는 @DisplayName ID → 실패" 1 python3 -I "$scripts/plan-check.py" .
rm -f "$A/x/"*.java

# --- plan-first ---
git add -A && git commit -qm base && git branch -q -M main && git update-ref refs/remotes/origin/main HEAD
printf 'M\tserver/src/main/A.java\n' > changed.txt
expect "계획 먼저: 계획 전 plan으로 코드 → 실패" 1 bash "$scripts/plan-first.sh" work/2026-01-01-x/api changed.txt
expect "계획 먼저: plan 없는 폴더로 코드 → 실패" 1 bash "$scripts/plan-first.sh" work/2026-09-09-none/api changed.txt
printf '# Plan\n\n## 층과 바꿀 파일\n\n## 증명\n\n| ID | 상황 → 기대 | 테스트 |\n| --- | --- | --- |\n' > docs/work/2026-01-01-x/plan.md
git add -A && git commit -qm tmpl && git update-ref refs/remotes/origin/main HEAD
expect "계획 먼저: 템플릿 그대로(증명 행 없음) → 실패" 1 bash "$scripts/plan-first.sh" work/2026-01-01-x/api changed.txt
plan $'| X-01 | a | X01Test |'; git add -A && git commit -qm plan && git update-ref refs/remotes/origin/main HEAD
expect "계획 먼저: 증명 테스트가 main에 없음(tests 층 전) → 실패" 1 bash "$scripts/plan-first.sh" work/2026-01-01-x/api changed.txt
test_class X01Test "X-01 정상 → 200" NOT_FOUND; git add -A && git commit -qm tests && git update-ref refs/remotes/origin/main HEAD
expect "계획 먼저: 승인된 plan과 테스트가 main에 있음 → 통과" 0 bash "$scripts/plan-first.sh" work/2026-01-01-x/api changed.txt
expect "계획 먼저: work 브랜치가 아니면 경고만" 0 bash "$scripts/plan-first.sh" fix/something changed.txt
printf 'M\tios/CLAUDE.md\nM\tworker/CLAUDE.md\n' > changed.txt
expect "계획 먼저: 폴더 안 문서(CLAUDE.md)는 코드가 아님 → 통과" 0 bash "$scripts/plan-first.sh" work/2026-09-09-none/docs changed.txt
printf 'A\tdocs/x.md\n' > changed.txt
expect "계획 먼저: 문서만 바꾸면 통과" 0 bash "$scripts/plan-first.sh" work/2026-09-09-none/intent changed.txt
printf 'M\tdocs/work/2026-01-01-x/spec.md\n' > changed.txt
expect "머지한 작업의 spec 수정 → 실패(어느 브랜치든)" 1 bash "$scripts/plan-first.sh" fix/typo changed.txt
printf 'A\tdocs/work/2026-09-09-new/spec.md\n' > changed.txt
expect "새 작업 폴더의 spec 추가 → 통과" 0 bash "$scripts/plan-first.sh" work/2026-09-09-new/spec changed.txt
rm -f changed.txt

# --- acceptance-lock ---
printf 'class Old {\n  @Tag("pending")\n  void t() { assertThat(1).isEqualTo(1); }\n}\n' > "$A/x/OldTest.java"
git add -A && git commit -qm old && base=$(git rev-parse HEAD)
lock_case() { # 이름, 기대, 파일, 내용
  git reset -q --hard "$base"; mkdir -p "$(dirname "$3")"; printf '%s\n' "$4" > "$3"; git add -A && git commit -qm c
  expect "$1" "$2" bash "$scripts/acceptance-lock.sh" "$base" HEAD false
}
lock_case "잠금: 새 인수 테스트 추가 → 통과(라벨 없이)" 0 "$A/x/NewTest.java" 'class NewTest {}'
lock_case "잠금: 새 테스트에 @Component → 실패" 1 "$A/x/EvilTest.java" '@Component class EvilTest {}'
lock_case "잠금: support/ 새 파일 → 실패" 1 "$A/support/Helper.java" 'class Helper {}'
lock_case "잠금: Test.java가 아닌 새 파일 → 실패" 1 "$A/x/Fake.java" 'class Fake {}'
git reset -q --hard "$base"
sed -i.bak '/@Tag("pending")/d' "$A/x/OldTest.java" && rm -f "$A/x/OldTest.java.bak"; git add -A && git commit -qm untag
expect "잠금: pending 줄만 삭제 → 통과" 0 bash "$scripts/acceptance-lock.sh" "$base" HEAD false
git reset -q --hard "$base"
sed -i.bak 's/isEqualTo(1)/isEqualTo(2)/' "$A/x/OldTest.java" && rm -f "$A/x/OldTest.java.bak"; git add -A && git commit -qm change
expect "잠금: 머지된 테스트 내용 변경 → 실패" 1 bash "$scripts/acceptance-lock.sh" "$base" HEAD false
expect "잠금: 내용 변경 + tests-approved → 통과" 0 bash "$scripts/acceptance-lock.sh" "$base" HEAD true
git reset -q --hard "$base"
git rm -q "$A/x/OldTest.java"; git commit -qm del
expect "잠금: 머지된 테스트 삭제 → 실패" 1 bash "$scripts/acceptance-lock.sh" "$base" HEAD false
git reset -q --hard "$base"
printf '# 표\n' > "$A/x/REVIEW.md"; git add -A && git commit -qm doc && base2=$(git rev-parse HEAD)
git rm -q "$A/x/REVIEW.md"; git commit -qm deldoc
out=$(GITHUB_OUTPUT="$repo/out.txt" bash "$scripts/acceptance-lock.sh" "$base2" HEAD false 2>/dev/null; cat "$repo/out.txt")
case "$out" in *content_changed=false*) ok "잠금: 문서만 지우면 위반이지만 pending 검사는 부르지 않음";; *) no "잠금: 문서만 지우면 위반이지만 pending 검사는 부르지 않음";; esac

exit $fail
