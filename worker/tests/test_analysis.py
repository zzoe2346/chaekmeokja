"""분석 실험(ANL): 문장 나누기, OpenCV 표시 판별, LLM 답 검사, 분석기 끝까지(macOS)."""

from __future__ import annotations

import io
import sys
from types import SimpleNamespace

import cv2
import numpy as np
import pytest
from PIL import Image, ImageDraw, ImageFont

from chaekmeokja_worker.analysis import marks
from chaekmeokja_worker.analysis.analyzers import LlmPickAnalyzer, RuleFirstAnalyzer, _groups
from chaekmeokja_worker.analysis.llm import Llm, LlmFailed
from chaekmeokja_worker.analysis.ocr import Line, Word
from chaekmeokja_worker.analysis.page import Box
from chaekmeokja_worker.analysis.sentences import PageSentence, confidence, split
from chaekmeokja_worker.analyzer import is_valid

FONT = "/System/Library/Fonts/AppleSDGothicNeo.ttc"
on_mac = pytest.mark.skipif(sys.platform != "darwin", reason="Apple Vision은 macOS에서만 돈다")


def line(index: int, y: float, *texts: str, conf: float = 1.0) -> Line:
    """단어 너비 0.1씩 왼쪽부터 놓은 줄."""
    words = tuple(Word(t, Box(0.1 + 0.11 * i, y, 0.1, 0.03), index) for i, t in enumerate(texts))
    return Line(" ".join(texts), conf, Box.union([w.box for w in words]), words)


@pytest.mark.display("ANL-02 V1 문장 부호로 끝난 단어에서 문장을 끊는다")
def test_split_on_sentence_end():
    lines = [
        line(0, 0.10, "우리는", "읽는다.", "그러나"),
        line(1, 0.15, "기억은", "적다.", "“정말?”"),
        line(2, 0.20, "그렇다."),
    ]

    texts = [s.text for s in split(lines)]

    assert texts == ["우리는 읽는다.", "그러나 기억은 적다.", "“정말?”", "그렇다."]


@pytest.mark.display("ANL-02 V2 줄 간격이 크면 끊고 쪽 번호는 버린다")
def test_split_on_large_gap_and_drop_numbers():
    lines = [
        line(0, 0.02, "습관의", "힘"),
        line(1, 0.20, "작은", "행동이"),
        line(2, 0.25, "쌓인다."),
        line(3, 0.30, "습관은", "남는다."),
        line(4, 0.90, "23"),
    ]

    texts = [s.text for s in split(lines)]

    assert texts == ["습관의 힘", "작은 행동이 쌓인다.", "습관은 남는다."]


@pytest.mark.display("ANL-02 V3 문장 상자는 줄마다 합친 상자와 전체 상자")
def test_sentence_bbox_has_line_boxes():
    sentence = split([line(0, 0.10, "가나", "다라"), line(1, 0.15, "마바.")])[0]

    bbox = sentence.bbox()

    assert len(bbox["lines"]) == 2
    assert bbox["y"] == pytest.approx(0.10)
    assert bbox["y"] + bbox["h"] == pytest.approx(0.18)


@pytest.mark.display("ANL-02 V4 신뢰도는 글자 수로 가중한 평균")
def test_confidence_weighted_by_chars():
    lines = [line(0, 0.1, "가나다라", conf=1.0), line(1, 0.2, "마바", conf=0.4)]

    assert confidence(lines) == pytest.approx((4 * 1.0 + 2 * 0.4) / 6)
    assert confidence([]) is None


def page_with_marks() -> tuple[np.ndarray, list[PageSentence]]:
    """1000×1000 종이. 0번 문장 단어 둘에 노란 칠, 1번 문장 아래 파란 줄, 2번 문장은 표시 없음."""
    rgb = np.full((1000, 1000, 3), 245, np.uint8)
    rows = []
    for row, y in enumerate((0.10, 0.20, 0.30)):
        words = tuple(Word(f"단어{i}", Box(0.1 + 0.2 * i, y, 0.18, 0.04), row) for i in range(3))
        rows.append(PageSentence(" ".join(w.text for w in words), words))
    cv2.rectangle(rgb, (100, 98), (480, 142), (250, 235, 90), -1)  # 0번 문장 앞 두 단어
    for x in range(110, 680, 30):  # 글자 대신 떨어진 검은 네모
        cv2.rectangle(rgb, (x, 105), (x + 20, 132), (20, 20, 20), -1)
    cv2.line(rgb, (100, 242), (680, 244), (160, 50, 30), 5)  # 1번 문장 밑줄(RGB 파랑 계열 아님: 진한 갈색 펜)
    return rgb, rows


@pytest.mark.display("ANL-03 V1 형광펜·밑줄 문장을 찾고 표시 없는 문장은 뺀다")
def test_marks_detects_highlighter_and_underline():
    rgb, rows = page_with_marks()

    found = marks.detect(rgb, rows, marks.MarkSettings())

    assert found == {0: marks.HIGHLIGHTER, 1: marks.UNDERLINE}


@pytest.mark.display("ANL-03 V2 문장 몫 기준을 넘지 못하면 표시가 아니다")
def test_marks_respects_sentence_share():
    rgb, rows = page_with_marks()

    found = marks.detect(rgb, rows, marks.MarkSettings(sentence_share=0.9))

    assert 0 not in found


@pytest.mark.display("ANL-04 V1 이어진 같은 종류는 같은 묶음 번호")
def test_groups_follow_runs_of_same_kind():
    found = {
        1: ("highlighter", "opencv"),
        2: ("highlighter", "opencv"),
        3: ("underline", "opencv"),
        5: ("highlighter", "opencv"),
    }

    assert _groups(6, found) == {1: 1, 2: 1, 3: 2, 5: 3}


def fake_llm(reply: str, stop_reason: str = "end_turn") -> Llm:
    llm = Llm({"ANTHROPIC_API_KEY": "test-key"})
    response = SimpleNamespace(stop_reason=stop_reason, content=[SimpleNamespace(type="text", text=reply)])
    llm._client = SimpleNamespace(messages=SimpleNamespace(create=lambda **kwargs: response))
    return llm


@pytest.mark.display("ANL-05 V1 순위 답에서 범위 밖·중복·불리언 번호를 버린다")
def test_rank_drops_invented_numbers():
    llm = fake_llm('{"picks": [2, 2, 9, true, 0, 1, 3]}')

    assert llm.rank(["가", "나", "다", "라"]) == [2, 0, 1, 3]


@pytest.mark.display("ANL-05 V2 표시 답에서 범위 밖 번호와 모르는 종류를 버린다")
def test_pick_marks_validates_items():
    reply = (
        '{"marked": [{"idx": 1, "type": "underline"}, {"idx": 7, "type": "highlighter"}, {"idx": 0, "type": "circle"}]}'
    )

    assert fake_llm(reply).pick_marks(b"jpeg", ["가", "나"]) == {1: "underline"}


@pytest.mark.display("ANL-05 V3 키가 없거나 답이 잘리면 LlmFailed")
def test_llm_failures():
    with pytest.raises(LlmFailed) as missing:
        Llm({}).rank(["가"])
    with pytest.raises(LlmFailed) as truncated:
        fake_llm('{"picks": [0', stop_reason="max_tokens").rank(["가"])

    assert missing.value.kind == "llm_unavailable"
    assert truncated.value.kind == "llm_invalid"


def book_page() -> bytes:
    """한국어 본문 5줄. 1~2줄 일부 형광펜, 3줄 한 문장 밑줄. 머리글과 쪽 번호."""
    image = Image.new("RGB", (1800, 2400), (250, 248, 240))
    draw = ImageDraw.Draw(image)
    body = ImageFont.truetype(FONT, 46)
    small = ImageFont.truetype(FONT, 32)
    draw.text((150, 120), "습관의 힘", font=small, fill=(90, 90, 90))
    lines = [
        "우리는 매일 많은 글을 읽는다. 그러나 기억에 남는",
        "것은 적다. 남기려면 다시 꺼내 봐야 한다. 꺼내 보는",
        "일은 귀찮지만 효과가 크다. 작은 행동이 쌓여 습관이",
        "된다. 습관은 장소와 시간에 기대어 있다. 그래서 시작은",
        "작게 해야 한다. 오늘 한 문장만 다시 읽어 보자.",
    ]
    draw.rectangle([520, 394, 1700, 448], fill=(250, 235, 90))
    draw.rectangle([150, 484, 820, 538], fill=(250, 235, 90))
    for i, text in enumerate(lines):
        draw.text((150, 300 + i * 90), text, font=body, fill=(25, 25, 25))
    draw.line([(300, 632), (1240, 635)], fill=(30, 50, 160), width=5)
    draw.text((880, 2250), "23", font=small, fill=(90, 90, 90))
    out = io.BytesIO()
    image.save(out, "JPEG", quality=92)
    return out.getvalue()


@on_mac
@pytest.mark.display("ANL-06 V1 RuleFirst가 형광펜 2문장과 밑줄 1문장을 찾는다")
def test_rule_first_end_to_end(monkeypatch):
    monkeypatch.delenv("ANTHROPIC_API_KEY", raising=False)

    result = RuleFirstAnalyzer().analyze(book_page())

    marked = {s.raw_text: s.mark_type for s in result.sentences if s.mark_type}
    assert is_valid(result)
    assert result.low_ocr is False
    assert marked == {
        "남기려면 다시 꺼내 봐야 한다.": "highlighter",
        "꺼내 보는 일은 귀찮지만 효과가 크다.": "highlighter",
        "습관은 장소와 시간에 기대어 있다.": "underline",
    }
    assert all(s.llm_rank is None for s in result.sentences)


@on_mac
@pytest.mark.display("ANL-06 V2 키 없는 LlmPick은 표시 없이 문장만")
def test_llm_pick_without_key(monkeypatch):
    monkeypatch.delenv("ANTHROPIC_API_KEY", raising=False)

    result = LlmPickAnalyzer().analyze(book_page())

    assert is_valid(result)
    assert len(result.sentences) >= 8
    assert all(s.mark_type is None for s in result.sentences)


@on_mac
@pytest.mark.display("ANL-06 V3 글자가 없는 사진은 low_ocr")
def test_blank_page_is_low_ocr():
    out = io.BytesIO()
    Image.new("RGB", (800, 1000), (250, 248, 240)).save(out, "JPEG")

    result = RuleFirstAnalyzer().analyze(out.getvalue())

    assert result.low_ocr is True
    assert result.sentences == ()
    assert is_valid(result)
