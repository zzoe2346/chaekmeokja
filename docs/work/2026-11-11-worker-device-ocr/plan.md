# Plan: 기기 OCR을 기본으로, 워커는 OCR 없이 분석

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state
- 서버는 `clientOcr`를 "객체, 256KB 이하"로만 받아 `page_images.client_ocr`에 둔다(`photo` 모듈 `PhotoService.validate`). OpenAPI는 `JsonNode`. 앱은 보내지 않는다.
- 워커는 분석기 3종(#278)이 `analysis/ocr.read_lines`(Vision)만 쓰고, 기본은 `EmptyAnalyzer`, `Analyzer.analyze(image)` 한 인자. 가져가기는 `storage_key`만 읽는다. 열린 PR은 #276(QA 문서)뿐, 겹치지 않는다.
- 먼저 머지: 고칠 머지된 테스트 `server/src/test/java/com/chaekmeokja/acceptance/photocapture/Cap01RegisterPhotoTest.java` (폴더 없는 PR, /build가 연다). 같은 PR에서 `worker/tests/support/analyzers.py`의 분석기가 두 번째 인자 `client_ocr=None`을 받게 고친다(공통 도우미의 있던 줄이라 스택에서 못 고침).

## Shape
- 서버: `photo` 모듈 안 `ClientOcrRules`(모양 검사, 422 `details.fields.clientOcr`). 설정 `policies.photo-client-ocr-max-lines`·`-max-words-per-line`·`-max-line-chars`. `AppConfigResponse.Policies`에 `photoClientOcrMaxBytes`·`MaxLines`·`MaxWordsPerLine`·`MaxLineChars`. OpenAPI `ClientOcr`·`ClientOcrLine`·`ClientOcrWord`·`ClientOcrBox` 스키마(`RegisterPhoto.clientOcr`는 `JsonNode` 그대로, 문서만 바꿈).
- 워커: `ClaimedJob.client_ocr: dict | None`. `Analyzer.analyze(image, client_ocr=None)`, `run_in_child(path, image, client_ocr, timeout)`. `analysis/client_ocr.py`의 `parse(client_ocr, width, height) -> list[Line] | None`. `_Base.analyze`가 `parse` → 없으면 `WORKER_VISION_FALLBACK`·`OcrUnavailable`로 Vision 또는 `low_ocr`. `Settings.analyzer` 기본 RuleFirst, `Settings.vision_fallback`.
- 앱: `TextRecognizing` 프로토콜(가짜 인식기 자리), `VisionTextRecognizer`, `ClientOcrBuilder`(좌표 뒤집기, 소수 4자리, 단어 상자 나누기, 상한 검사) → `ClientOcr` JSON. `UploadQueue.enqueue(..., clientOcr: Data?)`가 사진 폴더에 `ocr.json`을 쓰고 `register`가 읽어 보낸다. 상한은 `GET /app-config`.

## Verify
- 서버: `cd server && ./gradlew test`
- 워커: `cd worker && uv run ruff check . && uv run ruff format --check . && uv run pytest`
- 앱: `cd ios && swift format lint --strict --recursive --configuration .swift-format Chaekmeokja ChaekmeokjaTests Packages`와 `ios/CLAUDE.md` 명령 절의 테스트 명령(`-derivedDataPath build/DerivedData`, `timeout 1800`)

## Units

### 1. 서버가 기기 OCR 결과를 정해진 모양일 때만 받는다
- Branch: server-client-ocr
- Depends on: none
- Done when: CAP-08
- Tests: V1, V2, V3, V4, V5, V6, V7, V8
- Touches: `photo` application(검사), `common` config·api(app-config), `docs/common/openapi.yaml`, `docs/common/conventions.md` "앱 설정"
- Risk: 계약, 자원소모
- Size: M

### 2. Linux 워커가 기기 OCR 결과로 문장과 표시를 만든다
- Branch: worker-client-ocr
- Depends on: 1
- Done when: WRK-07, WRK-08
- Tests: V9, V10, V11, V12, V13, V15, V16
- Touches: worker jobs(가져가기), analyzer(자식 프로세스 인자), analysis(검사·분석기), config
- Risk: 외부호출, 데이터노출
- Size: M

### 3. 설정 없이 띄운 워커가 RuleFirst로 분석하고, 문서가 결정과 맞는다
- Branch: worker-default-rule-first
- Depends on: 2
- Done when: WRK-09, intent의 ADR·문서 줄
- Tests: V14, V23
- Touches: worker config, `docs/dev/decisions`(0032, 0001, README), `docs/open-questions.md`, `docs/common/architecture.md`, `worker/CLAUDE.md`, `.env.example`
- Risk: none
- Size: S

### 4. 앱이 올리는 JPEG로 기기 OCR 결과를 만든다
- Branch: ios-client-ocr-builder
- Depends on: 1
- Done when: CAP-07(결과 모양)
- Tests: V18, V22, V24
- Touches: ios Upload(인식기, 결과 만들기)
- Risk: none
- Size: M

### 5. 찍은 사진마다 기기 OCR 결과를 붙여 등록한다
- Branch: ios-client-ocr-send
- Depends on: 4
- Done when: CAP-07(보내기, 다시 보내기)
- Tests: V17, V19, V20, V21
- Touches: ios Upload(큐, 처리), Features/Capture(찍기 흐름), APIClient(openapi.yaml 복사, 등록·app-config)
- Risk: 중복, 계약
- Size: M

## App-only
- 실제 iPhone에서 찍은 책 사진의 OCR 시간과 화면이 멈추지 않는지(V22는 시뮬레이터에서 그린 이미지만 본다).

## Rejected
- 새 API `PUT /photos/{id}/ocr`와 저장소 파일: spec Decisions에서 버림.
- 서버 단위를 검사·app-config·OpenAPI 셋으로 나누기: 셋 다 같은 계약 한 칸이라 따로 테스트할 사용자 동작이 없다.
- 앱 한 단위: 결과 만들기와 큐 저장·다시 보내기가 서로 다른 테스트 묶음이라 L이 된다.

## Deferred
- spec Deferred 그대로(대체 OCR 엔진, 다시 OCR 요청, Vision 버전 차이, `engine` 지표).
