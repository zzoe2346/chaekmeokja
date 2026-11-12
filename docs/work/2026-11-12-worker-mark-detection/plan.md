# Plan: 실제 사진에서 형광펜·밑줄 문장을 놓치지 않는 표시 판정 (WRK-10)

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state
- `analysis/marks.py`가 고정 밝기 잉크(`ink_value_max` 110)·몫 기준(`sentence_share` 0.5)만으로 판정한다. RuleFirst(`analyzers.py`)가 `marks.detect`를 부른다(WRK-09 머지됨).
- 시험 사진 13장과 기기 OCR은 저장소 밖(앞 세션 scratchpad)에만 있다. 이 일과 겹치는 열린 PR 없음(#289·#290은 iOS).

## Shape
- `MarkSettings`: `hue_min` 26, `word_coverage` 0.4, `sentence_share` 0.4, 새 칸 `ink_ratio_max` 0.75·`underline_vertical_join` 5·`sentence_min_chars` 16. `ink_value_max` 칸과 `WORKER_MARK_INK_VALUE_MAX`는 지움.
- `build_masks`: 종이 밝기(V 닫기) 대비 비율 잉크 또는 색 펜 → 세로 팽창 → 가로 열기 → 세로 3px. `sentence_marks`: 많은 쪽 종류 글자 수로 몫 또는 최소 글자.
- 회귀 자료 `worker/tests/fixtures/marks/`(p<n>.jpg, p<n>.ocr.json, answers.json). 함수 이름·인자는 그대로.

## Verify
- `cd worker && uv run ruff check . && uv run ruff format --check . && uv run pytest`
- 단위: `cd worker && uv run pytest tests/test_marks.py tests/test_marks_regression.py`

## Units

### 1. 실제 사진 13장에서 표시 문장이 정답과 같다
- Branch: mark-detection
- Depends on: none
- Done when: WRK-10
- Tests: V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11, V12, V13, V14
- Touches: worker analysis(marks), worker tests(fixtures), `.env.example`, 루트 `CLAUDE.md`, docs(dev/experiments, open-questions, roadmap)
- Risk: 자원소모
- Size: M

## App-only
none

## Rejected
- 회귀 자료·문서를 뒤 단위로 나누기: 판정 결과가 처음 나오는 곳은 규칙 단위라, 뒤 단위의 V1~V3·V13은 구현 전에도 통과해 아무것도 확인하지 않는다.

## Deferred
- spec Deferred 그대로(굵은 글꼴의 가짜 밑줄, 그림자 경계, 주황 형광펜, SEO-21 비교).
