# Report: 기기 OCR을 기본으로, 워커는 OCR 없이 분석

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first

- design: `clientOcr` 상한(줄 300, 줄당 단어 120, 줄 글 500자)을 서버 `policies`에 둠 (spec Decisions, 위험: 자원소모, 묻지 않음)
- slice: 폴더 서버·워커·앱 셋에 걸쳐 단위 다섯. 서버 계약(1), 워커(2·3), 앱(4·5)은 1 뒤로 서로 기다리지 않아 폴더를 둘로 나눌 수 있었음

## Assumptions

- slice: 시험용 분석기(`worker/tests/support/analyzers.py`)의 두 번째 인자는 스택 층이 아니라 먼저 머지할 폴더 없는 PR에서 더함 (`ship_check` 검사 3이 공통 도우미의 있던 줄 바꾸기를 막음)
- slice: `Analyzer.analyze(image, client_ocr=None)`로 두 번째 인자에 기본값 None (분석기를 한 인자로 부르는 기존 `test_analysis.py`가 그대로 돌게)
- slice: V16은 #278로 이미 맞음(`pyobjc`가 darwin 표시). 단위 2에 두되 구현 전에도 통과할 것으로 봄
- slice: V23은 워커 테스트(`ADR 0032 V23 …`)가 `../docs`를 읽어 확인하고, 문서 고치기와 함께 단위 3에 둠 (문서만 고치는 단위로는 자동 테스트 자리가 없음)
- slice: V17은 찍기 흐름(원본 → JPEG → 인식기)이 처음 생기는 단위 5에 둠. 좌표 뒤집기는 단위 4가 만들지만 V17 한 테스트가 두 판정을 같이 봄
- slice: 앱의 OCR 파일은 사진 폴더(`<업로드 키>/`) 안 `ocr.json` (사진 파일이 이미 키 폴더 안에 있어 spec의 `<업로드 키>.ocr.json`과 같은 자리, 폴더를 지우면 함께 지워짐)

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |

## Not tested
