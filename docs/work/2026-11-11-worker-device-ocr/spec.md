# Spec: 기기 OCR을 기본으로, 워커는 OCR 없이 분석

intent: [intent.md](intent.md) · previous: [`2026-11-05-photo-capture`](../2026-11-05-photo-capture/spec.md)(`clientOcr` 칸, CAP-01), [`2026-11-05-worker-foundation`](../2026-11-05-worker-foundation/spec.md)(분석기, 가져가기)
depends: none
roadmap: 워커 (로드맵 워커 절에는 번호가 없다. `queue_status`는 999로 본다)
linear: SEO-55

이 폴더가 `clientOcr` 모양(CAP-07·08)과 워커의 기기 OCR 읽기(WRK-07~09)의 기준 문서다. 분석기 코드는 PR #278(`worker/src/chaekmeokja_worker/analysis/`)이 기준이다.

## Design

### 흐름

```
앱: 찍기 → 전처리(PhotoProcessor, 긴 변 2048 JPEG) → 그 JPEG로 Vision OCR → clientOcr JSON을 사진 옆 파일로 저장
앱 ── POST /sessions/{id}/photos { ..., clientOcr } ──▶ 서버: 모양 검사(CAP-08) → page_images.client_ocr
앱 ── PUT 사진, POST /photos/{id}/uploaded ──▶ 작업 analyze_photo
워커: 가져가기에서 storage_key와 client_ocr를 같이 읽음 → 분석기(사진 바이트, client_ocr)
      client_ocr를 다시 검사 → 쓸 수 있으면 그 줄·단어로 문장 나누기·표시 판별·추천
      못 쓰면 Vision이 있는 워커는 Vision OCR, 없으면 low_ocr
```

### clientOcr 모양 (version 1)

```json
{
  "version": 1,
  "engine": "apple-vision",
  "imageWidth": 1536,
  "imageHeight": 2048,
  "lines": [
    {
      "text": "우리는 매일 많은 글을 읽는다.",
      "confidence": 0.98,
      "box": { "x": 0.08, "y": 0.12, "w": 0.81, "h": 0.03 },
      "words": [
        { "text": "우리는", "box": { "x": 0.08, "y": 0.12, "w": 0.09, "h": 0.03 } }
      ]
    }
  ]
}
```

- 좌표는 이미지 크기에 대한 비율(0~1)이고 원점은 왼쪽 위다. `page_sentences.bbox`와 같은 `x·y·w·h` 이름이다.
- `imageWidth`·`imageHeight`는 OCR한 이미지(= 올리는 JPEG)의 픽셀 크기다.
- `words`는 줄 `text`를 공백으로 나눈 순서 그대로다. 단어 글을 공백 하나로 이으면 줄 `text`의 앞뒤 공백을 뺀 것과 같다.
- `lines` 순서는 앱이 읽은 순서다. 워커는 지금처럼 위에서 아래로(`y`, `x`) 다시 정렬한다.

### 서버 검사 (CAP-08)

`POST /sessions/{sessionId}/photos`의 `clientOcr`. `null`이거나 없으면 지금처럼 받는다. 있으면 아래를 모두 지켜야 하고, 어기면 `422 VALIDATION_FAILED`, `details.fields.clientOcr`, 사진 행 없음.

| 칸 | 규칙 |
| --- | --- |
| 전체 | 객체. 직렬화 크기 `photo-client-ocr-max-bytes`(256KB) 이하(지금 그대로) |
| `version` | 정수 1. 다른 값·없음은 422 |
| `engine` | 문자열 1~40자 |
| `imageWidth`, `imageHeight` | 정수 1~10000 |
| `lines` | 배열, 0~`photo-client-ocr-max-lines`(300)개 |
| `lines[].text` | 공백만이 아닌 문자열, 1~`photo-client-ocr-max-line-chars`(500)자 |
| `lines[].confidence` | 숫자 0~1 |
| `lines[].box`, `words[].box` | `x·y·w·h` 모두 숫자, 각 0~1, `w`·`h` > 0, `x + w` ≤ 1, `y + h` ≤ 1 (부동소수 오차 0.001 허용) |
| `lines[].words` | 배열, 1~`photo-client-ocr-max-words-per-line`(120)개 |
| `words[].text` | 공백이 없는 문자열 1자 이상 |

- 모르는 칸은 받는다(앞으로 칸을 더할 수 있게). 저장은 받은 객체 그대로다.
- 단어 글과 줄 글이 맞는지는 서버가 보지 않는다. 워커가 본다(아래).
- `GET /app-config`에 상한 넷(`photoClientOcrMaxBytes`, `photoClientOcrMaxLines`, `photoClientOcrMaxWordsPerLine`, `photoClientOcrMaxLineChars`)을 더한다. 앱이 넘는 결과를 보내지 않게 한다. 필드 추가라 이미 나간 앱은 깨지지 않는다.
- 같은 키 지문은 지금처럼 직렬화한 `clientOcr`를 넣는다(ADR 0010). 그래서 앱은 같은 사진에 처음 만든 결과를 그대로 다시 보낸다(CAP-07).

### 워커 (WRK-07, WRK-08, WRK-09)

- **가져가기**: `analyze_photo`의 돌려받는 값에 `page_images.client_ocr`를 더한다. 쓰는 칸은 바뀌지 않는다(ADR 0012).
- **분석기 입력**: `Analyzer.analyze(image: bytes, client_ocr: dict | None) -> AnalysisResult`. 자식 프로세스에 그대로 넘긴다.
- **다시 검사** (`analysis/client_ocr.py`): 서버 규칙(상한 숫자는 빼고 모양·범위)에 더해
  - 단어 글을 이은 것이 줄 글과 같다.
  - `imageWidth`·`imageHeight`가 받은 사진을 바로 세운 크기와 같다.
  - 하나라도 어기면 "못 씀"이다. 예외를 내지 않는다.
- 쓸 수 있으면 지금 `ocr.read_lines`가 주는 것과 같은 `Line`·`Word`로 바꿔, 그 뒤(문장 나누기, `low_ocr`, 표시 판별, 추천)를 그대로 탄다. `ocr_confidence`는 줄 신뢰도의 글자 수 가중 평균(지금 `sentences.confidence`).
- 없거나 못 쓰면:
  - Vision을 쓸 수 있으면(macOS, `WORKER_VISION_FALLBACK`이 켜짐) 지금처럼 Vision OCR.
  - 아니면 문장 없이 `low_ocr`로 끝낸다(`AnalysisResult.low_ocr = true`). 작업은 `done`이다. 실패가 아니다.
- **로그**: 사진 ID와 종류만(`client_ocr=used|missing|invalid`, `ocr=vision|none`). 글·단어·좌표는 남기지 않는다.
- **기본 분석기**: `WORKER_ANALYZER`가 비면 `chaekmeokja_worker.analysis.analyzers:RuleFirstAnalyzer`.
- **설정**

| 환경 변수 | 기본 | 뜻 |
| --- | --- | --- |
| `WORKER_ANALYZER` | RuleFirst (바뀜) | 분석기 |
| `WORKER_VISION_FALLBACK` | `true` | `client_ocr`를 못 쓸 때 Vision으로 대신할지. Vision이 없는 OS에서는 켜져 있어도 쓰지 않는다. 테스트가 Linux를 흉내 낼 때 끈다 |

### 앱 (CAP-07)

- `PhotoProcessor`가 만든 JPEG를 다시 디코딩해 OCR한다(올리는 바이트와 같은 이미지). 원본이나 전처리 전 이미지로 하지 않는다.
- Vision `RecognizeTextRequest`: `accurate`, 언어 `ko-KR`·`en-US`, 언어 보정 켬. 워커 `ocr.py`와 같은 설정이다.
- 단어 상자: 줄 글을 공백으로 나누고 단어마다 `boundingBox(for: range)`를 받는다. 못 받거나 너비가 0이면 줄 상자를 글자 수 비율로 나눈다(워커 `ocr._words`와 같은 규칙).
- Vision 좌표(원점 왼쪽 아래)를 왼쪽 위 원점으로 바꾼다.
- 좌표와 신뢰도는 소수 4자리로 반올림해 쓴다. 2048px에서 0.0001은 약 0.2픽셀이라 판별에 영향이 없고, JSON 크기가 약 40% 준다(보통 한 쪽 약 30KB). 반올림 뒤 `w`·`h`가 0이면 0.0001로 둔다(서버는 `w`·`h` > 0). 그래도 `x + w`는 1을 0.001보다 넘지 않는다(서버 허용 오차).
- 결과 JSON은 사진 파일 옆(`<업로드 키>.ocr.json`, 앱 전용 폴더)에 한 번 쓰고, 등록·다시 등록·앱 다시 켠 뒤 등록이 모두 이 파일을 보낸다. 사진 파일을 지울 때 함께 지운다.
- OCR이 실패하거나 줄이 0개면 `clientOcr: null`로 등록한다. 사진 올리기는 막지 않는다.
- 만든 JSON이 서버 상한(줄 수, 줄당 단어 수, 줄 글자 수, 256KB)을 넘으면 `clientOcr: null`로 등록한다. 상한 숫자는 `GET /app-config`로 받는다(정책 숫자를 앱에 박지 않는다). 등록이 422로 막혀 사진이 올라가지 못하는 일이 없게 한다.
- OCR은 큐에 넣기 전, 화면 스레드 밖에서 한다. 로그·분석 이벤트에 OCR 글을 남기지 않는다.

### 문서

- 새 ADR `0032-ocr-on-device.md` "OCR은 기기에서 하고, 워커는 기기 OCR 결과로 분석한다". ADR 0001은 상태를 "대체됨(0032)"으로 바꾼다. `decisions/README.md` 목록도.
- `open-questions.md`: "기기 OCR과 서버 OCR" 항목을 지우고, "워커 처리 규칙"의 OCR 엔진 문장을 0032로 바꾼다.
- `roadmap.md` 워커 절: "한국어 OCR 후보 비교" 줄을 이 폴더로 바꾼다.
- `architecture.md`: 구성도 워커 칸 "OCR · OpenCV" → "OpenCV · LLM", 핵심 흐름 1을 "앱이 OCR한 결과로 워커가…"로.
- `worker/CLAUDE.md` "하는 일" 1을 "앱이 보낸 OCR(`client_ocr`)을 읽는다. 못 쓰면 Vision(macOS) 또는 `low_ocr`"로.
- `.env.example`: `WORKER_ANALYZER` 기본, `WORKER_VISION_FALLBACK`.

## Decisions

- ADR 0001을 비교 실험 없이 대체한다(intent Q1). 기기와 워커가 같은 Apple Vision이다.
- `clientOcr`가 없으면 `low_ocr`, macOS 워커는 Vision으로 대신 (intent Q2). 새 OCR 서비스는 Out of scope.
- 기본 분석기 RuleFirst (intent Q4).
- `clientOcr`는 지금 사진 등록 칸으로 보낸다. 새 API(`PUT /photos/{id}/ocr`)와 저장소 파일은 버림. 계약·DB 칸이 이미 있고 올리기는 뒤에서 돌아 OCR 시간을 사용자가 기다리지 않는다 (위험: 계약)
- 서버가 받을 때 검사하고 워커가 읽을 때 다시 검사한다. 서버만은 옛 규칙("아무 객체")으로 이미 저장된 값과 DB에 직접 들어간 값을 막지 못하고, 워커만은 앱 버그가 등록 성공 뒤에 숨는다. 워커 검사에 걸리면 `low_ocr`로 끝나 안전하다 (위험: 외부호출)
- `version: 1`을 둔 엄격한 모양, 모르는 버전은 422. 아무 객체나 받는 옛 규칙은 버림. 배포한 앱이 없고 지금 앱은 `clientOcr`를 보내지 않는다 (위험: 계약)
- 상한(줄 300, 줄당 단어 120, 줄 글 500자)은 서버 설정 `policies`에 둔다. 한국어 책 한 쪽은 20~40줄이라 넉넉하고, 256KB 상한과 함께 한 요청의 크기를 막는다 (위험: 자원소모, 묻지 않음)
- `imageWidth`·`imageHeight`를 워커가 사진 크기와 맞춰 본다. 앱이 다른 이미지로 OCR하면 상자가 어긋나 표시 판별이 조용히 틀리기 때문이다.
- 단어와 줄 글의 일치는 워커만 본다. 서버는 모양과 범위만 본다(규칙 중복을 줄임).
- 분석기 입력은 `analyze(image, client_ocr)` 두 인자. 테스트 지원 분석기(`worker/tests/support/analyzers.py`)도 두 번째 인자를 받게 준비 고치기로 바꾼다.
- 앱은 OCR 결과를 파일로 한 번 만들어 둔다. 다시 돌리면 결과가 조금만 달라도 같은 키 지문이 달라 `422 IDEMPOTENCY_KEY_REUSED`다.
- OpenAPI에서 `clientOcr`를 `JsonNode` 대신 version 1 모양 스키마로 보인다. iOS 생성 클라이언트가 타입으로 쓴다(ADR 0030). 서버 검사는 위 표대로 직접 한다(역직렬화 실패로 400이 나지 않게).
- Linux 설치: `pyobjc-framework-vision`은 이미 `sys_platform == 'darwin'` 표시라 Linux에서 빠진다(#278). `ocr.py`는 import 실패를 `OcrUnavailable`로 바꾼다(지금 그대로).
- 고칠 머지된 테스트: `server/src/test/java/com/chaekmeokja/acceptance/photocapture/Cap01RegisterPhotoTest.java` "CAP-01 V4 … clientOcr 작은 객체 → 201, 그대로 저장" (새 동작: V2, V1)
- Dependencies: none
<!-- 읽음: docs/dev/roadmap.md (순서·시작 전에), docs/open-questions.md (기기 OCR 실험 항목), docs/work/2026-11-05-photo-capture/spec.md·report.md (clientOcr 칸, 256KB), docs/work/2026-11-05-worker-foundation/spec.md·report.md (분석기, 가져가기), docs/work/2026-11-05-review-look-back/spec.md (low_ocr, P-REV-03), docs/dev/decisions/0001·0002 , docs/common/architecture.md, docs/dev/risk.md, docs/dev/experiments.md, server PhotoService·RegisterPhoto, ios Upload/PhotoProcessor·UploadQueue, 브랜치 poc/ios-ocr (TextRecognizer) -->

## Verify

- 서버 (CAP-08). 모두 `POST /sessions/{id}/photos`와 DB로 본다.
  - V1 (CAP-08) 줄 2개·단어 상자가 있는 올바른 version 1 → 201, `page_images.client_ocr`가 받은 객체와 같음 / `clientOcr: null`·칸 없음 → 201, `client_ocr` null
  - V2 (CAP-08) `version` 2, `version` 없음, `{ "engine": "vision", "text": "…" }` 같은 옛 모양 → 각각 422 `VALIDATION_FAILED`, `details.fields.clientOcr` 있음, 사진 행 없음 / 같은 본문에 `version: 1` 모양 → 201
  - V3 (CAP-08) 상자 `x: -0.01`, `w: 0`, `x: 0.6·w: 0.5`(합 1.1), `y`가 문자열 → 각각 422 `VALIDATION_FAILED`, `details.fields.clientOcr` 있음, 사진 행 없음 / `x: 0, w: 1`, `x: 0.5, w: 0.5005`(오차 안) → 201
  - V4 (CAP-08) 줄 301개 → 422 `VALIDATION_FAILED`, `details.fields.clientOcr` 있음, 사진 행 없음 / 300개 → 201. 한 줄에 단어 121개 → 같은 422 / 120개 → 201. 줄 글 501자 → 같은 422 / 500자 → 201
  - V5 (CAP-08) 줄 글이 공백만, `confidence` 1.5, `words` 빈 배열, 단어 글에 공백, `imageWidth` 0, `imageHeight` 10001, `engine` 빈 문자열·41자 → 각각 422 `VALIDATION_FAILED`, `details.fields.clientOcr` 있음, 사진 행 없음 / 고친 값, `imageHeight` 10000, `engine` 40자, `lines: []` → 201
  - V6 (CAP-08) 모양은 맞지만 직렬화 256KB 초과 → 422 `VALIDATION_FAILED`, `details.fields.clientOcr` 있음, 사진 행 없음 / 256KB 이하 → 201
  - V7 (CAP-05, CAP-08) 같은 키·같은 `clientOcr`로 다시 → 200, 같은 `photoId` / 같은 키에 단어 상자 하나만 다른 `clientOcr` → 422 `IDEMPOTENCY_KEY_REUSED`
  - V8 (CAP-08) OpenAPI 문서의 사진 등록 요청 `clientOcr`가 `version`·`lines`·`words`·`box`를 가진 스키마다 / `JsonNode`(빈 객체 스키마)가 아니다. `GET /app-config` → 상한 넷이 설정값(262144, 300, 120, 500)과 같음 / 설정을 바꾸면 응답도 바뀜
- 워커 (WRK-07~09). 실제 PostgreSQL·SeaweedFS와 분석기 자식 프로세스로 돈다. "Vision 없음"은 `WORKER_VISION_FALLBACK=false`로 흉내 낸다.
  - V9 (WRK-07) Vision 없음 + 형광펜 2문장·밑줄 1문장을 그린 사진 + 그 사진의 올바른 `client_ocr` → 작업 `done`, 사진 `ready`, 표시 문장이 형광펜 2·밑줄 1이고 같은 사진을 Vision 경로로 돌린 결과와 문장 글·표시가 같음(Vision 비교는 macOS에서만) / 같은 `client_ocr`에서 형광펜 단어 상자를 칠하지 않은 줄 위치로 옮긴 대조군 → 그 문장은 표시 없음 / `lines` 순서를 뒤섞은 `client_ocr` → 문장 글·표시가 원래 순서의 결과와 같음
  - V10 (WRK-07) 줄 신뢰도 1.0(글 40자)·0.4(글 10자) → `ocr_confidence` = (40×1.0 + 10×0.4)/50 / 모든 줄 신뢰도 0.5 → `low_ocr`, 문장 0 (P-REV-03)
  - V11 (WRK-08) Vision 없음 + `client_ocr` null → 작업 `done`(실패 아님), 사진 `low_ocr`, `page_sentences` 0행 / 같은 사진에 올바른 `client_ocr` → `ready`, 문장 있음 / Vision import 실패를 흉내 + `WORKER_VISION_FALLBACK=true`(기본) + `client_ocr` null → `low_ocr`, 작업 `done`
  - V12 (WRK-08) Vision 없음 + 못 쓰는 `client_ocr` 다섯(옛 모양 객체, `version` 2, 상자 범위 밖, `imageWidth`만 사진과 다름, `imageHeight`만 다름) → 각각 작업 `done`, 사진 `low_ocr` / 단어 글을 이은 것이 줄 글과 다름 → `low_ocr` / 고친 값 → `ready`. EXIF 회전이 있는 사진: 바로 세운 크기의 `client_ocr` → `ready` / 회전 전 크기(너비·높이 뒤바뀜) → `low_ocr`
  - V13 (WRK-08) macOS, Vision 켬 + `client_ocr` null → `ready`, 문장 있음(Vision이 대신함) / Vision 끔 → `low_ocr`. macOS, Vision 켬 + `version` 2 `client_ocr` → `ready`(Vision) / Vision 끔 → `low_ocr`
  - V14 (WRK-09) `WORKER_ANALYZER`가 빈 문자열이든 변수가 없든 + 형광펜 사진과 `client_ocr` → 둘 다 같은 표시 문장(RuleFirst) / `support.analyzers:` 빈 분석기 지정 → 문장 0. 시험용 분석기(`tests/support/analyzers.py`)가 모두 두 인자로 불려 기존 워커 테스트가 그대로 통과
  - V15 (WRK-07) V9·V12를 돈 뒤 워커 로그 → 사진 ID와 `client_ocr=used`·`invalid`가 있음 / `client_ocr`의 줄 글, 단어 글, 좌표 숫자는 없음
  - V16 (WRK-07) Linux 플랫폼으로 의존성을 풀면(`uv pip compile pyproject.toml --python-platform x86_64-unknown-linux-gnu`) `pyobjc`가 없고 `opencv-python-headless`는 있음 / macOS로 풀면 `pyobjc-framework-vision`이 있음
- 앱 (CAP-07). 단위 테스트는 가짜 인식기, V22만 실제 Vision(시뮬레이터).
  - V17 (CAP-07) 가짜 인식기가 Vision 좌표(원점 왼쪽 아래)로 줄 둘(위 줄 y 0.8, 아래 줄 y 0.1)을 주면 → `clientOcr.version` 1, 위 줄의 `box.y`가 아래 줄보다 작음 / 좌표를 뒤집지 않은 값이 아님. 원본 4032×3024를 찍으면 → 인식기가 받은 이미지와 `imageWidth`·`imageHeight`가 올리는 JPEG(긴 변 2048) 크기 / 원본 크기가 아님
  - V24 (CAP-07) 인식기가 `x: 0.081234567`, `confidence: 0.987654`를 주면 → JSON에 `0.0812`, `0.9877`(소수 4자리) / 반올림하지 않은 17자리 값이 아님. `x: 0.99996, w: 0.00004`(반올림하면 `w`가 0) → `x: 1.0`, `w: 0.0001`로 서버 규칙(`w` > 0, 합 오차 0.001 안)에 맞음 / `w: 0`으로 보내지 않음
  - V18 (CAP-07) 단어 하나의 상자를 인식기가 주지 않으면 → 그 단어 상자 = 줄 상자를 글자 수 비율로 나눈 값(워커 `ocr._words`와 같은 숫자) / 상자를 준 단어 → 받은 상자 그대로
  - V19 (CAP-07) 등록이 네트워크 오류로 실패한 뒤 다시 등록 → 두 요청의 `clientOcr`가 바이트까지 같고 인식기는 한 번만 불림 / 다시 찍기(REV-08, `replacesPhotoId`)로 바꾼 사진 → 인식기가 새 JPEG로 한 번 더 불리고 보낸 `clientOcr`가 옛 사진의 것과 다름
  - V20 (CAP-07) 앱을 다시 켜 등록 전 사진을 이어서 등록 → 저장해 둔 `.ocr.json`의 내용을 보냄, 인식기는 불리지 않음 / 사진을 지우면 `.ocr.json`도 없음
  - V21 (CAP-07) 인식기가 오류를 내거나 줄 0개, 또는 상한을 넘는 결과(줄 301개, 줄 글 501자, 한 줄 단어 121개) → 사진은 등록·올리기까지 가고 `clientOcr` null / 상한 이내 정상 → 객체
  - V22 (CAP-07) 실제 Vision으로 한국어 문장 두 줄을 그린 이미지를 OCR → 만든 JSON이 V1~V5의 서버 규칙(version 1, 0~1 상자, 단어 1개 이상, 단어 글을 이으면 줄 글)에 맞음
- 문서
  - V23 `docs/dev/decisions/0032-ocr-on-device.md`가 있고 0001의 상태가 "대체됨(0032)" / `open-questions.md`에 "기기 OCR과 서버 OCR" 항목이 없음

## Deferred

- PR #278(분석기 3종, `analysis/`)이 `main`에 머지된 뒤 시작한다. 작업 폴더가 아니라 `depends:`에 적지 못한다. `/queue`가 먼저 꺼내면 `/slice`가 Current state에서 멈춘다.
- Linux에서 도는 대체 OCR 엔진(CLOVA OCR, Tesseract 등): 새 외부 서비스라 따로 `/design`.
- `low_ocr` 사진에서 사용자가 "다시 OCR"을 요청하는 경로: 실제로 보이면.
- Vision 버전(iOS 버전) 차이로 OCR 결과가 달라지는 정도: 실험에 기록(`experiments.md`).
- `engine`·Vision 버전으로 결과를 나눠 보는 지표: 필요해지면.
