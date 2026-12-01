#!/usr/bin/env bash
# 화면×상태 스크린샷 갤러리 (SEO-222).
#
# Debug 앱의 상태 목록(`ScreenCatalog`, `-catalogDump`)을 읽어, 상태마다
#   xcrun simctl launch ... -screen X -state Y → 기다림 → xcrun simctl io ... screenshot
# 을 라이트·다크·가장 큰 글자로 찍고, 묶음별·상태별 행·모드별 열의 HTML 한 장(index.html)을 만든다.
# 찍은 뒤 시뮬레이터의 화면 모드와 글자 크기를 찍기 전 값으로 되돌린다.
#
# 쓰기 (ios/에서, Debug 앱을 그 시뮬레이터에 깐 뒤):
#   scripts/screen-gallery.sh <시뮬레이터 이름|UDID> <출력 폴더>
#   ONLY='review|library' scripts/screen-gallery.sh <시뮬레이터> <출력 폴더>   # "묶음 screen state"에 맞는 줄만
#   MODES='light' scripts/screen-gallery.sh <시뮬레이터> <출력 폴더>            # 모드 고르기(light dark large)
#
# 공용 'iPhone 17'은 다른 세션 테스트와 부딪친다. 전용 시뮬레이터를 만들어 쓴다.
set -euo pipefail

SIM="${1:?시뮬레이터 이름이나 UDID를 줄 것}"
OUT="${2:?출력 폴더를 줄 것(예: build/gallery)}"
ONLY="${ONLY:-}"
MODES="${MODES:-light dark large}"
WAIT="${WAIT:-3}"
BUNDLE=com.chaekmeokja.app.dev

cd "$(dirname "$0")/.."
mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd)"
TMP="$(mktemp -d)"

# 찍기 전 모드. 끝나면(실패해도) 이 값으로 되돌린다.
ORIGINAL_APPEARANCE="$(xcrun simctl ui "$SIM" appearance </dev/null)"
ORIGINAL_SIZE="$(xcrun simctl ui "$SIM" content_size </dev/null)"

restore() {
  xcrun simctl ui "$SIM" appearance "$ORIGINAL_APPEARANCE" </dev/null || true
  xcrun simctl ui "$SIM" content_size "$ORIGINAL_SIZE" </dev/null || true
  xcrun simctl status_bar "$SIM" clear </dev/null || true
  rm -rf "$TMP"
}
trap restore EXIT

# 상태 목록. 한 줄에 묶음<TAB>제목<TAB>screen<TAB>state.
# 앱이 표준 출력에 찍고 바로 끝난다. 출력은 파일로 받는다(시뮬레이터가 mktemp 폴더에는 쓰지 못해 출력 폴더에 둔다).
DUMP="$OUT/.catalog-dump.txt"
rm -f "$DUMP"
xcrun simctl launch --terminate-running-process --stdout="$DUMP" "$SIM" "$BUNDLE" -catalogDump \
  </dev/null >/dev/null
for _ in 1 2 3 4 5 6 7 8 9 10; do
  [[ -s "$DUMP" ]] && break
  sleep 1
done
sleep 1
CATALOG="$(awk -F'\t' 'NF==4' "$DUMP" 2>/dev/null || true)"
rm -f "$DUMP"
if [[ -z "$CATALOG" ]]; then
  echo "상태 목록을 읽지 못함. Debug 앱이 깔려 있는지, 출력 폴더가 /tmp 밖(예: build/gallery)인지 볼 것." >&2
  exit 1
fi
if [[ -n "$ONLY" ]]; then
  CATALOG="$(printf '%s\n' "$CATALOG" | awk -F'\t' -v re="$ONLY" '($1" "$3" "$4) ~ re')"
  if [[ -z "$CATALOG" ]]; then
    echo "ONLY='$ONLY'에 맞는 상태가 없음." >&2
    exit 1
  fi
fi
printf '%s\n' "$CATALOG" >"$OUT/catalog.tsv"

# 늦게 뜨는 상태(독서 중 화면이 뜬 뒤 등록 응답을 보내는 사진 한도)는 더 기다린다.
wait_for() {
  case "$1" in
    photoLimit) echo 6 ;;
    deletedToast | duplicate) echo 4 ;;
    *) echo "$WAIT" ;;
  esac
}

# 새 시뮬레이터의 첫 키보드 안내("밀어서 입력")가 책 추가 화면을 가리지 않게 끈다.
xcrun simctl spawn "$SIM" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true \
  </dev/null || true
xcrun simctl status_bar "$SIM" override --time 9:41 --batteryState charged --batteryLevel 100 \
  --cellularBars 4 --wifiBars 3 </dev/null

count=$(printf '%s\n' "$CATALOG" | wc -l | tr -d ' ')
for mode in $MODES; do
  case "$mode" in
    light) appearance=light size=large ;;
    dark) appearance=dark size=large ;;
    large) appearance=light size=accessibility-extra-extra-extra-large ;;
    *) echo "모르는 모드: $mode" >&2; exit 1 ;;
  esac
  xcrun simctl ui "$SIM" appearance "$appearance" </dev/null
  xcrun simctl ui "$SIM" content_size "$size" </dev/null
  mkdir -p "$OUT/$mode"
  n=0
  while IFS=$'\t' read -r group title screen state; do
    n=$((n + 1))
    args=(-screen "$screen")
    [[ "$state" != standard ]] && args+=(-state "$state")
    echo "[$mode $n/$count] $group / $title (${args[*]})"
    xcrun simctl launch --terminate-running-process "$SIM" "$BUNDLE" "${args[@]}" </dev/null >/dev/null
    sleep "$(wait_for "$state")"
    xcrun simctl io "$SIM" screenshot "$TMP/shot.png" </dev/null >/dev/null 2>&1
    # 원본 PNG(장당 1~2MB) 대신 줄인 JPEG. 갤러리 하나가 수십 MB를 넘지 않게.
    sips --resampleHeight 1400 -s format jpeg -s formatOptions 72 "$TMP/shot.png" \
      --out "$OUT/$mode/$screen-$state.jpg" >/dev/null
  done <<<"$CATALOG"
done
xcrun simctl terminate "$SIM" "$BUNDLE" </dev/null >/dev/null 2>&1 || true

# HTML 한 장. 묶음별 섹션, 상태별 행, 모드별 열.
python3 - "$OUT" "$MODES" <<'PY'
import html, pathlib, sys
from datetime import datetime, timezone

out = pathlib.Path(sys.argv[1])
modes = sys.argv[2].split()
labels = {"light": "라이트", "dark": "다크", "large": "가장 큰 글자"}
rows = [line.split("\t") for line in (out / "catalog.tsv").read_text().splitlines() if line.strip()]

groups = []
for group, title, screen, state in rows:
    if not groups or groups[-1][0] != group:
        groups.append((group, []))
    groups[-1][1].append((title, screen, state))

def esc(text):
    return html.escape(text, quote=True)

nav = "".join(
    f'<a href="#g{i}">{esc(g)} <span class="count">{len(items)}</span></a>' for i, (g, items) in enumerate(groups)
)
sections = []
for i, (group, items) in enumerate(groups):
    body = []
    for title, screen, state in items:
        args = f"-screen {screen}" + ("" if state == "standard" else f" -state {state}")
        shots = []
        for mode in modes:
            src = f"{mode}/{screen}-{state}.jpg"
            if (out / src).exists():
                shots.append(
                    f'<figure class="shot"><button type="button" class="open" data-src="{esc(src)}" '
                    f'data-caption="{esc(group)} / {esc(title)} — {labels.get(mode, mode)}">'
                    f'<img loading="lazy" src="{esc(src)}" alt="{esc(title)}, {labels.get(mode, mode)}"></button>'
                    f"<figcaption>{labels.get(mode, mode)}</figcaption></figure>"
                )
            else:
                shots.append(f'<figure class="shot missing"><div>없음</div><figcaption>{labels.get(mode, mode)}</figcaption></figure>')
        body.append(
            f'<article class="state"><header><h3>{esc(title)}</h3><code>{esc(args)}</code></header>'
            f'<div class="shots">{"".join(shots)}</div></article>'
        )
    sections.append(f'<section id="g{i}"><h2>{esc(group)}</h2>{"".join(body)}</section>')

stamp = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
page = f"""<title>책먹자 화면 상태</title>
<meta name="claude:viewport-fit-sides" content="cover">
<link rel="preconnect" href="https://fonts.googleapis.com">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Noto+Sans+KR:wght@400;500;700&family=IBM+Plex+Mono:wght@400;500&display=swap">
<style>
/* 레이아웃: 위에 묶음 칩, 아래로 묶음 섹션. 상태 한 줄 = 제목과 실행 인자, 그 아래 모드 셋을 나란히. */
:root {{
  --bg: #f4f5f7; --surface: #ffffff; --fg: #1b1d22; --muted: #5f6672; --line: #dde1e7; --accent: #2f6f5e;
  --sans: "Noto Sans KR", -apple-system, "Apple SD Gothic Neo", sans-serif;
  --mono: "IBM Plex Mono", ui-monospace, Menlo, monospace;
}}
@media (prefers-color-scheme: dark) {{ :root:not([data-theme="light"]) {{
  --bg: #121417; --surface: #1b1e23; --fg: #e9ebef; --muted: #9aa2ae; --line: #2c3139; --accent: #7cc4ad; color-scheme: dark; }} }}
:root[data-theme="dark"] {{ --bg: #121417; --surface: #1b1e23; --fg: #e9ebef; --muted: #9aa2ae; --line: #2c3139; --accent: #7cc4ad; color-scheme: dark; }}
* {{ box-sizing: border-box; }}
body {{ background: var(--bg); color: var(--fg); font-family: var(--sans); line-height: 1.5;
  padding-left: max(16px, env(safe-area-inset-left, 0px)); padding-right: max(16px, env(safe-area-inset-right, 0px)); padding-block: 24px 64px; }}
.wrap {{ max-width: 1120px; margin: 0 auto; display: grid; gap: 32px; }}
.intro h1 {{ font-size: 1.6rem; margin: 0 0 4px; text-wrap: balance; }}
.intro p {{ margin: 0; color: var(--muted); max-width: 65ch; }}
.intro code, .state code {{ font-family: var(--mono); font-size: .8rem; }}
nav {{ display: flex; flex-wrap: wrap; gap: 8px; }}
nav a {{ text-decoration: none; color: var(--fg); background: var(--surface); border: 1px solid var(--line);
  border-radius: 999px; padding: 4px 12px; font-size: .9rem; }}
nav a:hover, nav a:focus-visible {{ border-color: var(--accent); outline: none; }}
nav .count {{ color: var(--muted); font-variant-numeric: tabular-nums; }}
section {{ display: grid; gap: 16px; scroll-margin-top: 16px; }}
section h2 {{ font-size: 1.15rem; margin: 0; padding-bottom: 6px; border-bottom: 2px solid var(--accent); }}
.state {{ background: var(--surface); border: 1px solid var(--line); border-radius: 12px; padding: 14px; display: grid; gap: 10px; min-width: 0; }}
.state header {{ display: flex; flex-wrap: wrap; align-items: baseline; gap: 4px 12px; }}
.state h3 {{ margin: 0; font-size: 1rem; }}
.state code {{ color: var(--muted); }}
.shots {{ display: grid; grid-template-columns: repeat({len(modes)}, minmax(0, 1fr)); gap: 12px; max-width: 760px; }}
.shot {{ margin: 0; display: grid; gap: 4px; min-width: 0; }}
.shot figcaption {{ font-size: .78rem; color: var(--muted); text-align: center; }}
.shot .open {{ all: unset; cursor: zoom-in; display: block; border-radius: 14px; overflow: hidden; border: 1px solid var(--line); }}
.shot .open:focus-visible {{ outline: 2px solid var(--accent); outline-offset: 2px; }}
.shot img {{ display: block; width: 100%; height: auto; }}
.shot.missing div {{ aspect-ratio: 1206 / 2622; max-width: 100%; display: grid; place-items: center; border: 1px dashed var(--line); border-radius: 14px; color: var(--muted); }}
dialog {{ border: none; padding: 0; background: transparent; max-width: 100vw; max-height: 100vh; }}
dialog::backdrop {{ background: rgb(0 0 0 / .75); }}
dialog figure {{ margin: 0; display: grid; gap: 8px; justify-items: center; }}
dialog img {{ max-height: 86vh; width: auto; border-radius: 18px; }}
dialog figcaption {{ color: #fff; font-size: .9rem; }}
@media (max-width: 480px) {{ .shots {{ gap: 6px; }} .state {{ padding: 10px; }} }}
</style>
<div class="wrap">
  <header class="intro">
    <h1>책먹자 화면 상태</h1>
    <p>Debug 앱을 <code>-screen 화면 -state 상태</code>로 열어 찍은 진짜 화면. 가짜 데이터, iOS 시뮬레이터, {len(rows)}개 상태 × {len(modes)}개 모드. 찍은 때 {stamp}. 그림을 누르면 크게 보임.</p>
  </header>
  <nav>{nav}</nav>
  {"".join(sections)}
</div>
<dialog id="viewer"><figure><img id="viewer-img" alt=""><figcaption id="viewer-cap"></figcaption></figure></dialog>
<script>
const viewer = document.getElementById("viewer");
document.addEventListener("click", (event) => {{
  const button = event.target.closest(".open");
  if (button) {{
    document.getElementById("viewer-img").src = button.dataset.src;
    document.getElementById("viewer-cap").textContent = button.dataset.caption;
    viewer.showModal();
  }} else if (event.target.closest("dialog")) {{
    viewer.close();
  }}
}});
</script>
"""
(out / "index.html").write_text(page)
print(f"갤러리: {out / 'index.html'}")
PY
