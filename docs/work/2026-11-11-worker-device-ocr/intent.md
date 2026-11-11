# Intent: 기기 OCR을 기본으로, 워커는 OCR 없이 분석

## Problem

- 워커의 OCR은 Apple Vision이라 macOS에서만 돈다(`worker/src/chaekmeokja_worker/analysis/ocr.py`). 워커를 Linux 서버에 올리면 사진에서 문장을 만들지 못한다.
- 기본 분석기는 문장을 만들지 않는 `EmptyAnalyzer`다. 설정을 바꾸지 않으면 사진을 찍어도 되짚어 보기에 문장이 없다.
- ADR [0001](../../dev/decisions/0001-ocr-on-server.md)은 "OCR은 서버에서"로 정했고, 기기 OCR과 비교하는 실험을 남겨 두었다(`open-questions.md` "기기 OCR과 서버 OCR"). 기기와 워커가 같은 Apple Vision이라 비교로 얻을 것이 적다.

## Outcome

- iPhone이 찍은 사진마다 기기 안에서 Apple Vision OCR을 하고, 줄과 단어 상자를 사진 등록에 함께 보낸다.
- 워커는 OCR을 하지 않고, 저장된 기기 OCR 결과와 사진으로 문장을 만들고 형광펜·밑줄을 판별하고 추천을 붙인다. 그래서 어느 OS에서든 돈다.
- 기본 분석기가 RuleFirst(OpenCV 규칙)다. 설정 없이 띄운 워커가 문장과 표시를 채운다.
- 기기 OCR 결과가 없거나 쓸 수 없는 사진은 낮은 인식(`low_ocr`)으로 끝나 이미 있는 다시 찍기·직접 입력 화면(REV-08)으로 간다. 워커가 macOS면 지금의 Vision OCR로 대신한다(개발용).
- ADR 0001을 대체하는 새 ADR이 있고, 열린 질문의 "기기 OCR과 서버 OCR" 항목은 지워진다.

## Done when

| ID | 사용자 스토리 | 완료 기준 |
| --- | --- | --- |
| CAP-07 | 사용자는 사진을 찍으면 기기에서 글자를 읽어 함께 올릴 수 있다 | 앱이 올리는 JPEG와 같은 이미지로 OCR해 줄·단어·상자를 `clientOcr`로 보낸다. 같은 사진을 다시 보내도 처음 만든 결과를 그대로 보낸다 |
| CAP-08 | 사용자가 보낸 기기 OCR 결과는 정해진 모양일 때만 저장된다 | 서버가 `clientOcr`의 모양(버전, 줄, 단어, 0~1 상자, 개수·길이 상한)을 검사하고 어기면 `422 VALIDATION_FAILED` |
| WRK-07 | 사용자는 Linux 워커에서도 사진의 문장과 표시를 받는다 | Vision 없이 `client_ocr`와 사진으로 문장·표시·추천을 만든다. 같은 OCR 결과면 macOS의 Vision 경로와 같은 문장과 표시가 나온다 |
| WRK-08 | 기기 OCR 결과가 없는 사진도 멈추지 않는다 | `client_ocr`가 없으면 Vision이 없는 워커는 `low_ocr`로 끝낸다. Vision이 있는 워커는 Vision으로 대신한다 |
| WRK-09 | 운영자는 설정 없이 워커를 띄워도 분석이 된다 | `WORKER_ANALYZER`가 비어 있으면 RuleFirst가 돈다 |

- ADR 0001을 대체하는 ADR이 있고, `open-questions.md`·`roadmap.md`·`worker/CLAUDE.md`·`architecture.md`가 그 결정과 맞는다.

## Out of scope

- Linux에서 도는 다른 OCR 엔진(CLOVA OCR, Tesseract 등). 새 외부 서비스라 따로 정한다.
- 서버 OCR과 기기 OCR의 정확도 비교 실험.
- OCR 결과를 사용자가 고치는 화면, 쪽수 자동 인식(SEO-54).
- 워커를 Linux 서버에 실제로 배포하는 일.
- 표시 판별 규칙과 추천 프롬프트 바꾸기.
