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
- server-client-ocr: OpenAPI의 `clientOcr` 스키마는 테스트 classpath의 문서 설정(`OpenApiClientOcrConfig`)이 붙임 (main에 swagger 주석 의존성이 없고 spec `Dependencies: none`. 운영 서버는 api-docs가 꺼져 있어 문서 파일만 바뀜)
- server-client-ocr: app-config 상한 넷은 필수가 아닌 칸(`@Nullable`, NON_NULL) (`blurWarnBelow` 선례, 칸이 없던 응답을 읽는 앱 캐시·테스트가 깨지지 않게) (위험: 계약)
- server-client-ocr: 크기 상한을 먼저, 모양을 나중에 봄. 공백 판정에 NBSP 같은 유니코드 공백도 넣음 (리뷰 ② Low)
- worker-client-ocr: `WORKER_VISION_FALLBACK`은 부모가 설정에서 읽어 `run_in_child`로 넘기고, 자식이 자기 환경 변수로 둠 (자식은 spawn이라 부모 설정을 못 봄)
- worker-client-ocr: 로그에 쓸 `client_ocr_status`·`ocr_engine`을 `AnalysisResult`에 더함. DB에는 쓰지 않음
- worker-client-ocr: 워커는 개수 상한(줄·단어·글자 수)을 다시 보지 않고 모양·사진 크기·단어 이음만 봄 (상한은 서버 정책 값이라 받을 때 막음)
- worker-default-rule-first: `.env.example`에는 문장 없이 끝내는 `EmptyAnalyzer` 경로를 안내로 남김 (클래스는 지우지 않음)
- ios-client-ocr-builder: 줄 `text`는 Vision 줄 글이 아니라 단어 글을 공백 하나로 이은 것 (워커의 단어 이음 검사를 늘 맞춤, 리뷰 ①② Medium)
- ios-client-ocr-builder: 단어 상자를 못 받으면 Vision 줄 글(앞뒤 공백 포함)의 유니코드 스칼라 위치로 줄 상자를 나눔 (워커 `ocr._words`와 같은 숫자)
- ios-client-ocr-send: 기기 OCR은 `UploadQueue.enqueue`(actor, 화면 스레드 밖)에서 하고 `enqueue`가 async가 됨. `photo.jpg` → `ocr.json` → `meta.json` 순서로 씀
- ios-client-ocr-send: 등록 본문의 `clientOcr`는 다시 인코딩하지 않고 저장한 바이트를 본문 끝에 이어 붙임 (다시 보낼 때 바이트가 같아 같은 키 지문이 같음)
- ios-client-ocr-send: app-config 상한 넷 중 하나라도 없으면(옛 서버, 옛 캐시) OCR을 하지 않고 `clientOcr` 없이 등록
- ios-client-ocr-send: `clientOcr`를 담은 등록이 422면 `ocr.json`을 지우고 같은 키로 `clientOcr` 없이 한 번 더 등록 (리뷰 ② High)
- ios-client-ocr-send: `ocr.json`이 있는데 읽지 못하면(첫 잠금 해제 전) 이번 등록을 건너뛰고 다음 트리거에 다시 봄 (같은 키로 다른 본문을 보내지 않게)

## Changes

- server-client-ocr: Touches 밖으로 새 테스트 파일 `common/openapi/OpenApiClientOcrConfig.java`(문서 만들기 설정)를 더함
- server-client-ocr: iOS 패키지의 `openapi.yaml` 사본도 이 층에서 맞춤(`scripts/sync_openapi.sh`). IOS-11 V1이 사본과 문서를 바이트로 비교함
- ios-client-ocr-send: 큐를 다시 읽을 때 사진 폴더의 모르는 파일을 지우는 정리에서 `ocr.json`을 남김 (안 그러면 앱을 다시 켜면 지워짐, V20)
- ios-client-ocr-send: 리뷰 뒤 test 커밋을 하나 더함(422 뒤 다시 등록, 바이트 상한 경계, 본문 이어 붙이기, app-config 상한 읽기). app-config 읽기는 CAP-08 V8 이름으로 iOS 쪽에서 봄

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 계약: 옛 모양 `clientOcr`가 422 | Medium | kept | 배포한 앱이 없고 지금 앱은 `clientOcr`를 보내지 않음(spec Decisions) | server-client-ocr |
| 중복: 상한을 줄인 사이 같은 키 재시도가 422 | Medium | kept | 설정을 줄일 때만 나고, 256KB 상한도 전부터 재생보다 먼저 봄 | server-client-ocr |
| 테스트 빈틈: 상자 `h: 0`·`y + h` 합·오차를 넘는 합 | Medium | kept | Verify 밖. 구현은 x·y를 같은 규칙으로 보며 테스트만 없음 | server-client-ocr |
| 단어·줄 글의 NBSP 공백 | Low | fixed | `Character.isSpaceChar`도 공백으로 침 | server-client-ocr |
| app-config 새 칸 넷 | Low | kept | 필수 아님, 옛 앱이 깨지지 않음 | server-client-ocr |
| OpenAPI 스키마를 테스트 설정이 붙임 | Low | kept | spec "문서에서만 바꾼다"와 같음, 운영 api-docs는 꺼짐 | server-client-ocr |
| 자원소모: 워커가 개수 상한을 다시 보지 않음 | Medium | kept | 서버가 받을 때 막음. DB에 직접 넣은 값만 남음 | worker-client-ocr |
| 사진 크기와 `imageWidth`·`imageHeight`가 다름 | Medium | kept | 이미 None으로 막아 `invalid`, V12가 봄 | worker-client-ocr |
| `_is_space` 공백 글자를 리터럴로 비교 | Low | fixed | `str.isspace()`로 바꿈 (NBSP 포함) | worker-client-ocr |
| `parse`의 V12 밖 분기(NaN·bool, 신뢰도 범위, 상자 w·h 0)에 테스트 없음 | Low | kept | Verify 밖 | worker-client-ocr |
| 같은 높이의 단 배치에서 `(y, x)` 정렬 | Low | kept | Verify 밖, 뒤섞은 줄 순서는 V9가 봄 | worker-client-ocr |
| 자원소모: 기본 RuleFirst로 키가 있으면 LLM 추천을 부름 | Medium | kept | 이 폴더의 결정(ADR 0032). 키가 없으면 건너뛰고, 자식 프로세스 분석 시간 제한은 그대로 | worker-default-rule-first |
| V23 테스트가 roadmap·architecture·worker/CLAUDE.md는 보지 않음 | Low | kept | spec V23은 ADR 둘과 open-questions만 요구 | worker-default-rule-first |
| 시험용 분석기 두 인자 검사가 `signature.bind`만 봄 | Low | kept | 기존 워커 테스트 전체(75개) 통과로 같이 확인 | worker-default-rule-first |
| 줄 글에 공백이 겹치면 단어 이음과 달라 워커가 버림 | Medium | fixed | 줄 글을 단어 글을 이은 것으로 만듦 | ios-client-ocr-builder |
| V22가 읽은 글이 맞는지는 보지 않음 | Medium | kept | spec V22는 서버 규칙 적합만 요구. 글 품질은 기기·버전마다 다름 | ios-client-ocr-builder |
| 인식기 오류·취소를 nil로 묶음 | Medium | kept | spec CAP-07: 실패하면 `clientOcr` 없이 등록, 워커가 대체·`low_ocr` | ios-client-ocr-builder |
| 단어 없는 줄을 조용히 버림 | Low | kept | 서버 규칙이 단어 1개 이상을 요구 | ios-client-ocr-builder |
| 데이터유실: `clientOcr`가 422면 사진 폴더째 지움 | High | fixed | `ocr.json`을 지우고 `clientOcr` 없이 다시 등록 | ios-client-ocr-send |
| 중복: `ocr.json`을 못 읽으면 같은 키로 `clientOcr` 없이 보내 지문이 달라짐 | Medium | fixed | 파일이 있는데 못 읽으면 이번 등록을 건너뜀 | ios-client-ocr-send |
| 확정이 OCR 시간만큼 길어짐 | Medium | kept | spec "OCR은 큐에 넣기 전, 화면 스레드 밖". 카드는 먼저 닫힘. 실제 기기 시간은 plan App-only | ios-client-ocr-send |
| 본문 이어 붙이기·app-config 칸 읽기·바이트 상한 경계에 테스트 없음 | Medium | fixed | 테스트를 더함 | ios-client-ocr-send |
| `ocr.json` 쓰기가 실패하면 사진도 넣지 않음 | Low | kept | 사진 쓰기와 같은 디스크 문제, 확정 실패로 다시 시도함 | ios-client-ocr-send |
| 상한을 줄인 사이 같은 키 재등록이 422 → `clientOcr` 없이 다시 보내도 `IDEMPOTENCY_KEY_REUSED` | Low | kept | 서버 상한을 줄일 때만 남, server-client-ocr의 같은 위험 | ios-client-ocr-send |
| 다시 리뷰: 다시 등록이 422 코드를 보지 않아 `IDEMPOTENCY_KEY_REUSED`에도 `ocr.json`을 지우고 다시 보냄 | Medium | kept | 다시 리뷰의 새 지적이라 남김(`/build` 7). 같은 바이트를 다시 보내므로 `ocr.json`이 깨질 때만 남 | ios-client-ocr-send |
| 다시 리뷰: `ocr.json`을 영영 못 읽으면 그 사진이 `captured`에 머묾 | Medium | kept | 다시 리뷰의 새 지적. 사진은 남고, 첫 잠금 해제 전 같은 일시 오류를 위해 둠 | ios-client-ocr-send |
| 다시 리뷰: 422 원인이 `clientOcr`가 아니어도 한 번 더 보냄 | Low | kept | 요청 하나가 더 나갈 뿐, 그 뒤 있던 처리로 지움 | ios-client-ocr-send |

## Not tested

- server-client-ocr: V7은 구현 전에도 통과함. 같은 키 지문에 직렬화한 `clientOcr`가 전부터 들어가 같은 본문 200, 상자 하나 다르면 422가 이미 남
- server-client-ocr: 상자 `h: 0`, `y + h` > 1, 허용 오차를 넘는 합, `confidence` 경계, 모르는 칸을 받는지, 줄·단어가 객체가 아닌 것, `version: 1.0`, 바꾼 상한 설정이 등록 검사에 쓰이는지
- worker-client-ocr: V16은 구현 전에도 맞음(#278로 `pyobjc` darwin 표시가 이미 있음). 구현 전 실패는 새 모듈이 없어 테스트 파일을 못 모은 것
- worker-client-ocr: V13(Vision 대체)은 macOS에서만 돌고 Linux CI에서는 건너뜀
- worker-client-ocr: `WORKER_VISION_FALLBACK` 잘못된 값으로 시작 막기, 자식 환경 변수 전달의 단위 테스트, 자식 프로세스 로그
- worker-default-rule-first: V14의 시험용 분석기 두 인자 테스트는 구현 전에도 통과함(#279에서 이미 더함)
- worker-default-rule-first: 키가 있을 때 기본 경로의 추천, Linux에서 Vision 없이 도는 것(테스트는 `WORKER_VISION_FALLBACK=false`로 흉내)
- ios-client-ocr-builder: 줄 앞뒤 공백·단어 사이 공백 둘 이상인 줄, 줄 상자와 단어 상자가 모두 없는 줄, 실제 Vision이 단어 상자를 주는지
- ios-client-ocr-send: 실제 기기에서 OCR 시간과 확정 흐름이 멈추지 않는지(plan App-only), 여러 장을 거의 동시에 확정할 때 순서, 옛 사진(`ocr.json` 없음)을 다시 OCR하지 않는 것
- ios-client-ocr-send: `ocr.json`이 있는데 못 읽어 등록을 미루는 경로, 422 코드가 `VALIDATION_FAILED`가 아닌 경우, `registerBody`에 객체가 아닌 JSON, `AppModel`이 큐에 `ocr`를 넘기는 연결
