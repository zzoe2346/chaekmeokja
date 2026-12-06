"""사진 폴더를 분석기 여러 개로 돌려 결과를 사진 위에 그린다. DB·저장소 없이 돈다.

    cd worker
    uv run --env-file ../.env python -m chaekmeokja_worker.analysis.compare ~/Pictures/book-pages
    uv run python -m chaekmeokja_worker.analysis.compare a.jpg b.jpg --analyzers RuleFirst,LlmPick --out /tmp/cmp

- 결과: `<out>/index.html`(사진마다 분석기별 그림을 나란히), `<out>/result.json`(문장·표시·순위·걸린 시간).
- 기본 출력 폴더 `worker/.compare/`는 git이 무시한다. 실제 사진과 결과는 커밋하지 않는다.
- 그림: 형광펜 문장은 노랑, 밑줄 문장은 파랑, 표시 없는 문장은 회색 테두리. 추천 순위는 상자 왼쪽 위 숫자.
"""

from __future__ import annotations

import argparse
import html
import io
import json
import time
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont, ImageOps

from chaekmeokja_worker.analysis.analyzers import LlmPickAnalyzer, OcrOnlyAnalyzer, RuleFirstAnalyzer, with_ranks
from chaekmeokja_worker.analyzer import AnalysisResult, is_valid

ANALYZERS = {
    "OcrOnly": OcrOnlyAnalyzer,
    "RuleFirst": RuleFirstAnalyzer,
    "LlmPick": LlmPickAnalyzer,
}
SUFFIXES = {".jpg", ".jpeg", ".png", ".heic"}
COLORS = {"highlighter": (245, 190, 0), "underline": (40, 110, 230), None: (150, 150, 150)}
PREVIEW_EDGE = 1400
DEFAULT_OUT = Path(__file__).resolve().parents[3] / ".compare"


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(description="분석기 비교: 사진 위에 결과를 그린다")
    parser.add_argument("inputs", nargs="+", type=Path, help="사진 파일 또는 폴더")
    parser.add_argument("--analyzers", default=",".join(ANALYZERS), help="쉼표로 구분. 기본: 셋 다")
    parser.add_argument("--out", type=Path, default=DEFAULT_OUT)
    args = parser.parse_args(argv)

    names = [n.strip() for n in args.analyzers.split(",") if n.strip()]
    unknown = [n for n in names if n not in ANALYZERS]
    if unknown:
        parser.error(f"모르는 분석기: {', '.join(unknown)} (가능: {', '.join(ANALYZERS)})")
    photos = _photos(args.inputs)
    if not photos:
        parser.error("사진이 없다")

    args.out.mkdir(parents=True, exist_ok=True)
    analyzers = {name: ANALYZERS[name]() for name in names}
    report = []
    for photo in photos:
        data = _read(photo)
        entry = {"photo": photo.name, "results": {}}
        for name, analyzer in analyzers.items():
            started = time.monotonic()
            try:
                result = analyzer.analyze(data)
                # 워커는 추천을 누를 때만 따로 고른다(rank_photo). 비교 도구는 바로 붙여 한 장에 그린다
                if result.sentences and analyzer.llm.available:
                    result = with_ranks(result, analyzer.rank([s.raw_text for s in result.sentences]))
                error = None if is_valid(result) else "invalid_result"
            except Exception as exc:  # 도구라서 어떤 실패든 표에 적고 다음으로 간다
                result, error = None, type(exc).__name__
            seconds = time.monotonic() - started
            image_name = f"{photo.stem}.{name}.jpg"
            if result is not None:
                _draw(data, result).save(args.out / image_name, quality=85)
            entry["results"][name] = _summary(result, error, seconds, image_name if result is not None else None)
            print(f"{photo.name} {name}: {_line(entry['results'][name])}")
        report.append(entry)

    (args.out / "result.json").write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    (args.out / "index.html").write_text(_html(report, names), encoding="utf-8")
    print(f"열기: {args.out / 'index.html'}")


def _photos(inputs: list[Path]) -> list[Path]:
    found = []
    for item in inputs:
        if item.is_dir():
            found.extend(sorted(p for p in item.iterdir() if p.suffix.lower() in SUFFIXES))
        elif item.is_file():
            found.append(item)
    return found


def _read(photo: Path) -> bytes:
    """사진 바이트. HEIC(아이폰 기본 형식)은 macOS `sips`로 JPEG으로 바꿔 읽는다."""
    if photo.suffix.lower() != ".heic":
        return photo.read_bytes()
    import subprocess
    import tempfile

    with tempfile.TemporaryDirectory() as tmp:
        target = Path(tmp) / "photo.jpg"
        subprocess.run(
            ["sips", "-s", "format", "jpeg", str(photo), "--out", str(target)], check=True, capture_output=True
        )
        return target.read_bytes()


def _draw(data: bytes, result: AnalysisResult) -> Image.Image:
    with Image.open(io.BytesIO(data)) as raw:
        image = ImageOps.exif_transpose(raw).convert("RGB")
    scale = min(1.0, PREVIEW_EDGE / max(image.size))
    image = image.resize((round(image.width * scale), round(image.height * scale)))
    w, h = image.size
    overlay = Image.new("RGBA", image.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    font = _font(max(14, w // 50))
    for sentence in result.sentences:
        if not sentence.bbox:
            continue
        color = COLORS.get(sentence.mark_type, COLORS[None])
        for box in sentence.bbox.get("lines", [sentence.bbox]):
            rect = [box["x"] * w, box["y"] * h, (box["x"] + box["w"]) * w, (box["y"] + box["h"]) * h]
            if sentence.mark_type:
                draw.rectangle(rect, fill=(*color, 70), outline=(*color, 255), width=3)
            else:
                draw.rectangle(rect, outline=(*color, 160), width=1)
        if sentence.llm_rank:
            x, y = sentence.bbox["x"] * w, sentence.bbox["y"] * h
            draw.rectangle([x - 4, y - 4, x + font.size + 4, y + font.size + 4], fill=(200, 30, 60, 230))
            draw.text((x, y - 2), str(sentence.llm_rank), font=font, fill=(255, 255, 255, 255))
    if result.low_ocr:
        draw.rectangle([0, 0, w, font.size * 2], fill=(200, 30, 60, 200))
        draw.text((10, 4), "low_ocr", font=font, fill=(255, 255, 255, 255))
    return Image.alpha_composite(image.convert("RGBA"), overlay).convert("RGB")


def _font(size: int):
    try:
        return ImageFont.truetype("/System/Library/Fonts/AppleSDGothicNeo.ttc", size)
    except OSError:
        return ImageFont.load_default(size)


def _summary(result: AnalysisResult | None, error: str | None, seconds: float, image: str | None) -> dict:
    if result is None:
        return {"error": error, "seconds": round(seconds, 2)}
    return {
        "error": error,
        "seconds": round(seconds, 2),
        "image": image,
        "low_ocr": result.low_ocr,
        "ocr_confidence": None if result.ocr_confidence is None else round(result.ocr_confidence, 3),
        "sentences": [
            {
                "idx": idx,
                "text": s.raw_text,
                "mark_type": s.mark_type,
                "mark_group": s.mark_group,
                "llm_rank": s.llm_rank,
            }
            for idx, s in enumerate(result.sentences)
        ],
    }


def _line(summary: dict) -> str:
    if summary.get("image") is None:
        return f"실패 {summary['error']} ({summary['seconds']}초)"
    sentences = summary["sentences"]
    marked = sum(1 for s in sentences if s["mark_type"])
    ranked = sum(1 for s in sentences if s["llm_rank"])
    low = " low_ocr" if summary["low_ocr"] else ""
    counts = f"문장 {len(sentences)}, 표시 {marked}, 추천 {ranked}"
    return f"{counts}, 신뢰도 {summary['ocr_confidence']}{low} ({summary['seconds']}초)"


def _html(report: list[dict], names: list[str]) -> str:
    rows = []
    for entry in report:
        cells = []
        for name in names:
            summary = entry["results"][name]
            marked = "".join(
                f"<li class='{s['mark_type']}'>[{s['idx']}] {html.escape(s['text'])}</li>"
                for s in summary.get("sentences", [])
                if s["mark_type"]
            )
            ranked = "".join(
                f"<li>{s['llm_rank']}. [{s['idx']}] {html.escape(s['text'])}</li>"
                for s in sorted(summary.get("sentences", []), key=lambda s: s["llm_rank"] or 99)
                if s["llm_rank"]
            )
            image = f"<img src='{html.escape(summary['image'])}'>" if summary.get("image") else ""
            cells.append(
                f"<td><h3>{name}</h3><p>{html.escape(_line(summary))}</p>{image}"
                f"<h4>표시</h4><ul>{marked or '<li>없음</li>'}</ul>"
                f"<h4>추천</h4><ol>{ranked or '<li>없음</li>'}</ol></td>"
            )
        rows.append(f"<tr><th colspan='{len(names)}'>{html.escape(entry['photo'])}</th></tr><tr>{''.join(cells)}</tr>")
    return f"""<!doctype html><meta charset="utf-8"><title>분석기 비교</title>
<style>
body{{font-family:-apple-system,sans-serif;margin:16px;color:#222}} table{{border-collapse:collapse;width:100%}}
th{{text-align:left;background:#f2f2f2;padding:8px}} td{{vertical-align:top;padding:8px;width:{100 // len(names)}%}}
img{{width:100%;border:1px solid #ddd}} li.highlighter{{background:#fff3b0}}
li.underline{{border-bottom:2px solid #2a6ee6}}
ul,ol{{padding-left:18px;font-size:14px}} h3{{margin:4px 0}} h4{{margin:8px 0 2px}}
</style>
<h1>분석기 비교</h1><p>노랑: 형광펜, 파랑: 밑줄, 회색: 표시 없음, 빨간 숫자: 추천 순위</p>
<table>{"".join(rows)}</table>"""


if __name__ == "__main__":
    main()
