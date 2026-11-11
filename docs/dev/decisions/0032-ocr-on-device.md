# 0032. OCR은 기기에서 하고, 워커는 기기 OCR 결과로 분석한다

- 상태: 채택
- 날짜: 2026-11-11
- 대체: [0001](0001-ocr-on-server.md)

## 맥락

- 워커의 OCR은 Apple Vision이라 macOS에서만 돈다. Linux 서버에 올리면 사진에서 문장을 만들지 못한다.
- 0001은 "OCR은 서버에서"로 정하고, 기기 OCR과 비교하는 실험을 남겨 두었다. 기기와 워커가 같은 Apple Vision이라 비교로 얻을 것이 적다.
- 사진 등록 API에 `clientOcr` 칸과 `page_images.client_ocr` 칼럼이 이미 있다.

## 결정

- 앱이 올리는 JPEG로 기기 안에서 Apple Vision OCR을 하고, 줄·단어 상자를 사진 등록 `clientOcr`(version 1)로 보낸다.
- 서버는 받을 때 모양을 검사하고, 워커는 읽을 때 다시 검사한다(단어 글과 줄 글, 이미지 크기).
- 워커는 OCR을 하지 않고 `client_ocr`와 사진으로 문장 나누기, 표시 판별(OpenCV), 추천(LLM)을 한다. 그래서 어느 OS에서든 돈다.
- `client_ocr`가 없거나 못 쓰면 `low_ocr`로 끝낸다. macOS 워커는 `WORKER_VISION_FALLBACK`이 켜져 있으면 Vision으로 대신한다(개발용).
- 기본 분석기는 RuleFirst다.
- 모양과 규칙은 [`2026-11-11-worker-device-ocr` spec](../../work/2026-11-11-worker-device-ocr/spec.md).

## 근거

| 후보 | 장점 | 단점 |
| --- | --- | --- |
| 기기 OCR, 워커는 그 결과로 (고름) | 워커가 OS에 매이지 않음. 서버 비용 없음. 칸이 이미 있음 | 앱 업데이트 없이 OCR을 바꿀 수 없음. 기기·iOS 버전마다 결과가 조금 다를 수 있음 |
| 서버 OCR 유지(0001) | 알고리즘을 서버에서 바꿈 | macOS 워커에 매임 |
| Linux OCR 엔진(CLOVA OCR, Tesseract) | 서버에서 다시 처리 가능 | 새 외부 서비스·비용, 한국어 품질 확인 필요 |

## 대가와 재검토 조건

- 원본은 지금처럼 저장소에 올린다. 표시 판별은 서버(워커)에서 이미지로 한다.
- 기기 OCR이 없는 사진(옛 앱, OCR 실패)은 다시 찍기·직접 입력(REV-08)으로 간다.
- `low_ocr`가 많거나 Vision 버전 차이가 크면 Linux OCR 엔진을 따로 `/design`한다.
