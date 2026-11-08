# Spec: 워커 기반, 작업 큐 가져가기와 결과 저장 뼈대

intent: [intent.md](intent.md) · previous: none
depends: 2026-11-05-photo-capture (`page_images`, `processing_jobs`를 만드는 `V8__photos_and_jobs.sql`, 큐에 `analyze_photo`를 넣는 쪽), 2026-11-05-review-look-back (`page_sentences`를 만드는 `V9__review.sql`), 2026-11-05-highlight-my-sentences (`highlights.embedding`·`text_version`, `processing_jobs.highlight_id`를 만드는 `V11__highlight.sql`, 큐에 `embed_highlight`를 넣는 쪽, "워커가 지킬 것")
roadmap: 워커 (로드맵 워커 절에는 번호가 없다. `queue_status`는 999로 본다)
linear: SEO-18

큐 계약은 ADR [0011](../../dev/decisions/0011-job-queue-lease.md)·[0012](../../dev/decisions/0012-worker-writes-db.md), 테이블 모양은 [`photo-capture` spec](../2026-11-05-photo-capture/spec.md) "데이터", [`review-look-back` spec](../2026-11-05-review-look-back/spec.md) `page_sentences`, [`highlight-my-sentences` spec](../2026-11-05-highlight-my-sentences/spec.md) "데이터"·"워커가 지킬 것"을 따른다. 임베딩 모델은 ADR [0025](../../dev/decisions/0025-embedding-voyage.md).

## Design

### 한 작업의 흐름

```
가져가기 (짧은 트랜잭션, 커밋)          작업 processing, attempts+1, locked_until = now() + 임대
   ↓  받은 attempts = 내 시도 번호       analyze_photo: 사진 processing, storage_key
   ↓                                    embed_highlight: 보이는 글, text_version, deleted_at
처리 (트랜잭션 밖)
   analyze_photo   S3 GET → 분석(자식 프로세스, 제한 시간) → AnalysisResult
   embed_highlight Voyage 호출(HTTP 제한 시간) → 벡터
   ↓
완료 쓰기 (한 트랜잭션)                 작업 done + 종류별 결과     ← WHERE attempts = 내 번호
   또는 실패 쓰기 (한 트랜잭션)          재시도: queued, run_after / 끝: failed
```

- 시도 번호 조건이 0행이면(다른 워커가 다시 가져갔거나, 다시 찍기·책 지우기로 작업 행이 지워짐) 트랜잭션째 되돌리고 다음 작업으로 간다. 에러가 아니다.
- 시각은 모두 DB `now()`로 정하고 비교한다. 워커는 시각을 SQL 인자로 넘기지 않는다.
- 한 프로세스는 한 번에 작업 하나다. 늘리려면 프로세스를 더 띄운다.
- 작업 종류는 `analyze_photo`, `embed_highlight` 둘이다. V11의 `ck_processing_jobs_target`대로 `analyze_photo`는 `image_id`만, `embed_highlight`는 `highlight_id`만 있다.

### 가져가기 (WRK-01, WRK-03)

한 트랜잭션에서:

1. **다 쓴 것 끝내기**: `status = processing`, `locked_until <= now()`, `attempts >= 최대 횟수`인 작업을 `FOR UPDATE SKIP LOCKED`로 집어 작업 `failed`(`last_error = lease_expired`). `analyze_photo`면 그 사진도 `failed`.
2. **하나 집기**: `job_type IN ('analyze_photo', 'embed_highlight')`이고 (`queued`이며 `run_after <= now()`) 또는 (`processing`이며 `locked_until <= now()`이고 `attempts < 최대 횟수`)인 것 중 `run_after, id` 순으로 1건을 `FOR UPDATE SKIP LOCKED LIMIT 1`. 두 종류는 같은 순서로 섞어 가져간다.
3. 집은 작업: `status = processing`, `attempts = attempts + 1`, `locked_until = now() + 임대`, `updated_at = now()`.
   - `analyze_photo`: 사진 `status = processing`.
   - `embed_highlight`: 사진은 건드리지 않는다.
4. 커밋. 돌려받는 것: 작업 `id`, `job_type`, `attempts`와 종류별 값.
   - `analyze_photo`: `image_id`, 사진 `storage_key`
   - `embed_highlight`: `highlight_id`, `coalesce(edited_text, text)`, `text_version`, `deleted_at IS NOT NULL`

### 완료 쓰기 (WRK-02, WRK-06)

먼저 작업을 쓴다. `UPDATE processing_jobs SET status = done, locked_until = null WHERE id = ? AND attempts = ? AND status = processing`. 0행이면 되돌린다. 같은 트랜잭션에서 종류별로:

- `analyze_photo`
  - 그 사진의 `page_sentences`를 모두 지우고 `AnalysisResult.sentences`를 넣는다. 다시 처리해도 문장이 겹치지 않는다.
  - 사진 `UPDATE … SET status = ready, ocr_confidence = ? WHERE id = ?`.
  - `low_ocr` 판정은 워커 분석 폴더. 이 폴더는 늘 `ready`다.
- `embed_highlight` ("워커가 지킬 것" 그대로)
  - `UPDATE highlights SET embedding = ?, embedding_model = <설정 모델>, embedded_text_version = <읽은 버전> WHERE id = ? AND text_version = <읽은 버전> AND deleted_at IS NULL`.
  - 이 UPDATE가 0행이어도 작업은 `done`이다. 글이 바뀌었으면 서버가 새 작업을 이미 넣었다.
- 가져갈 때 문장이 지워져 있었으면 Voyage를 부르지 않고 작업만 `done`으로 쓴다.

### 실패 쓰기 (WRK-03)

- 실패 종류(`last_error`)는 정해진 값만 쓴다. 예외 메시지는 쓰지 않는다.

| 종류 | 작업 | 언제 |
| --- | --- | --- |
| `storage_not_found` | analyze | 저장소에 키가 없음 |
| `storage_error` | analyze | 저장소 연결·시간 초과·그 밖의 S3 오류 |
| `too_large` | analyze | 객체 크기가 `photo-max-bytes`를 넘음(받기 전에 크기로 판단) |
| `timeout` | analyze | 분석이 제한 시간을 넘음 |
| `analyzer_error` | analyze | 분석기가 예외를 냄 |
| `analyzer_crashed` | analyze | 분석 프로세스가 결과 없이 끝남 |
| `invalid_result` | analyze | 분석 결과가 아래 "결과 검사"를 어김 |
| `embedding_timeout` | embed | Voyage 호출이 제한 시간을 넘음 |
| `embedding_error` | embed | Voyage 연결 오류, 2xx가 아닌 응답, 응답 모양이 다름(JSON 아님, `data[0].embedding` 없음), 벡터 길이가 1024가 아님 |
| `lease_expired` | 둘 다 | 임대가 끝났는데 횟수를 다 씀(가져가기 1) |

- `attempts < 최대 횟수`: 작업 `queued`, `run_after = now() + 간격[attempts]`(1→30초, 2→2분, 3→10분), `locked_until = null`. `analyze_photo`면 사진 `queued`.
- `attempts >= 최대 횟수`: 작업 `failed`. `analyze_photo`면 사진 `failed`.
- 모두 `WHERE id = ? AND attempts = ? AND status = processing`. 0행이면 되돌린다.
- **임베딩 재시도와 기다리는 작업**: 서버는 문장마다 `queued` 작업을 하나만 둔다(`ux_processing_jobs_embed_queued`). 워커가 처리하는 동안 사용자가 문장을 고치면 같은 문장에 새 `queued` 작업이 생긴다. 이때 처리 중인 작업을 `queued`로 되돌리면 유니크 위반이다.
  - 재시도 UPDATE에 조건을 더한다: 같은 `highlight_id`의 `embed_highlight` `queued` 작업이 없을 때만.
  - 그 조건으로 0행이고 내 작업이 아직 내 시도 번호면, 작업을 `done`(`locked_until = null`)으로 끝낸다. 새 글은 기다리는 작업이 맡는다.
  - 조건을 본 뒤 서버가 넣어 유니크 위반(SQLSTATE `23505`)이 나도, 되돌리고 같은 `done` 쓰기를 한다.

### 분석기 (WRK-04)

```python
class Analyzer(Protocol):
    def analyze(self, image: bytes) -> AnalysisResult: ...

@dataclass(frozen=True)
class Sentence:
    raw_text: str
    bbox: dict | None = None
    llm_rank: int | None = None
    llm_prompt_version: str | None = None
    mark_type: str | None = None        # highlighter · underline
    mark_group: int | None = None
    mark_detected_by: str | None = None # opencv · llm

@dataclass(frozen=True)
class AnalysisResult:
    ocr_confidence: float | None
    sentences: tuple[Sentence, ...] = ()
```

- `page_sentences.idx`는 `sentences`의 순서(0부터)다.
- 기본은 `EmptyAnalyzer`(`ocr_confidence = None`, 문장 없음). 설정 `WORKER_ANALYZER`(모듈 경로 `패키지.모듈:클래스`)로 바꾼다. 테스트는 이것으로 느린·실패하는·죽는·문장을 내는 분석기를 넣는다.
- 작업마다 `spawn` 자식 프로세스에서 돈다. 부모는 `analyze-timeout`만큼 기다리고, 넘으면 자식을 `terminate` → 1초 뒤 `kill`하고 `timeout`으로 실패 쓰기. 늦게 온 결과는 읽지 않는다.
- 결과는 파이프로 받는다. 자식이 예외를 내면 종류만(`analyzer_error`), 결과 없이 끝나면 `analyzer_crashed`.
- **결과 검사**: 쓰기 전에 부모가 본다. 어기면 `invalid_result`로 실패 쓰기.
  - `raw_text`가 빈 글이 아니다.
  - `llm_rank`는 null이거나 1~4이고, 같은 값이 두 번 없다.
  - `mark_type`은 null·`highlighter`·`underline`, `mark_detected_by`는 null·`opencv`·`llm`.
  - `mark_type`·`mark_group`·`mark_detected_by`는 셋 다 null이거나 셋 다 있다(V9 주석).

### 임베딩 (WRK-06)

- `POST <WORKER_EMBED_ENDPOINT>`, 본문 `{ "input": [보이는 글], "model": <WORKER_EMBED_MODEL> }`, 헤더 `Authorization: Bearer <VOYAGE_API_KEY>`. 응답의 `data[0].embedding`을 쓴다.
- 보내는 것은 문장 글뿐이다. 사용자 ID, 이메일, 책 제목은 보내지 않는다(ADR 0025).
- 자식 프로세스를 쓰지 않는다. HTTP 연결·읽기 제한 시간(`WORKER_EMBED_TIMEOUT_SECONDS`)이 임대보다 짧다.
- HTTP 클라이언트 재시도는 끈다. 재시도는 큐가 한다(WRK-03).
- 4xx(키 오류 포함)도 `embedding_error`로 다시 시도한다. 횟수를 다 쓰면 `failed`로 남아 보인다.

### 실행 (WRK-05)

- `cd worker && uv run --env-file ../.env python -m chaekmeokja_worker`
- 반복: 가져가기 → 없으면 `idle-sleep` 쉬기 → 있으면 처리. 쉬기는 멈춤 표시를 기다리는 방식(`threading.Event.wait`)이라 쉬는 중의 종료 신호에 바로 깬다.
- `SIGTERM`·`SIGINT`: 멈춤 표시만 한다. 처리 중인 작업은 끝까지(최대 제한 시간) 하고, 새로 가져가지 않고 종료 코드 0.
- DB 연결 오류는 프로세스를 죽이지 않는다. 오류 종류를 남기고 `idle-sleep` 뒤 다시 연결한다.
- 로그(표준 `logging`)에는 작업 ID, 작업 종류, 사진 ID 또는 문장 ID, 시도 번호, 실패 종류, 걸린 ms만. 사진 바이트, 문장 글, 분석 결과 본문, 벡터, 예외 메시지, 접속 정보, API 키는 남기지 않는다.

### 설정

환경 변수에서 읽는다. 기존 `.env`의 이름을 그대로 쓰고 워커 것만 `WORKER_`를 붙인다. 정책 값은 코드에 박지 않는다.

| 환경 변수 | 기본 | 뜻 |
| --- | --- | --- |
| `POSTGRES_HOST`, `POSTGRES_PORT`, `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD` | `localhost`, 5432, 나머지는 `.env` | DB |
| `S3_ENDPOINT`, `S3_ACCESS_KEY`, `S3_SECRET_KEY`, `S3_BUCKET`, `S3_REGION` | `http://localhost:8333`, 키는 필수, `us-east-1` | 저장소(ADR 0018) |
| `VOYAGE_API_KEY` | 필수 | 임베딩(ADR 0025) |
| `WORKER_EMBED_ENDPOINT` | `https://api.voyageai.com/v1/embeddings` | 테스트는 가짜 서버 주소 |
| `WORKER_EMBED_MODEL` | `voyage-3.5-lite` | `embedding_model`에 그대로 쓴다 |
| `WORKER_EMBED_TIMEOUT_SECONDS` | 10 | Voyage 연결·읽기 |
| `WORKER_JOB_LEASE_SECONDS` | 60 | P-JOB-01 임대 |
| `WORKER_ANALYZE_TIMEOUT_SECONDS` | 50 | 분석 제한. 읽기·쓰기 몫을 남기려고 임대보다 짧다 |
| `WORKER_RETRY_DELAYS_SECONDS` | `30,120,600` | P-JOB-02 간격 |
| `WORKER_MAX_ATTEMPTS` | 4 | P-JOB-02 처음 포함 |
| `WORKER_STORAGE_TIMEOUT_SECONDS` | 5 | S3 연결·읽기 |
| `WORKER_PHOTO_MAX_BYTES` | 8388608 | 서버 `photo-max-bytes`와 같은 값 |
| `WORKER_IDLE_SLEEP_SECONDS` | 1 | 큐가 비었을 때 |
| `WORKER_ANALYZER` | `chaekmeokja_worker.analyzer:EmptyAnalyzer` | 분석기 |

- 필수 값이 없거나 숫자가 아니면 시작하지 않고, 변수 이름만 적고 종료 코드 2. 값은 출력하지 않는다.
- 간격 개수는 `최대 횟수 − 1`이어야 한다. 다르면 시작하지 않는다.
- 제한 시간(`ANALYZE`·`EMBED`)이 임대 이상이면 시작하지 않는다.

### 폴더

```
worker/
├── pyproject.toml          의존성, ruff·pytest 설정
├── uv.lock
├── .python-version         3.12
├── src/chaekmeokja_worker/
│   ├── __main__.py         실행 반복, 신호
│   ├── config.py           환경 변수 → Settings
│   ├── jobs.py             JobQueue: claim, complete_*, fail (SQL은 여기만)
│   ├── storage.py          PhotoStorage: get(key) → bytes
│   ├── analyzer.py         Analyzer, AnalysisResult, Sentence, EmptyAnalyzer, 결과 검사, 자식 프로세스 실행
│   ├── embedder.py         Embedder: embed(text) → list[float] (Voyage HTTP)
│   └── worker.py           작업 하나 처리: claim → 종류별 처리 → complete/fail
└── tests/
    ├── conftest.py         PostgreSQL·SeaweedFS 컨테이너, 가짜 Voyage 서버, 스키마, 표시 이름 (채점 파일 후보)
    ├── support/            데이터 넣기, 시험용 분석기 (test-writer 준비 고치기 자리)
    └── test_*.py
```

- `JobQueue` 이름은 서버의 `JobQueue`(ADR 0004)와 같은 일을 하는 워커 쪽 짝이다. 서로 코드를 가져다 쓰지 않는다.

### 테스트

- DB: Testcontainers로 `pgvector/pgvector:pg16`(서버와 같은 이미지). 세션마다 한 번 띄우고 `server/src/main/resources/db/migration/V*.sql`을 버전 순으로 그대로 적용한다. 스키마의 기준은 서버 마이그레이션 하나다.
- 저장소: Testcontainers로 `chrislusf/seaweedfs:4.50`(`mini -bucket=…`, compose와 같은 명령).
- Voyage: 표준 라이브러리 `http.server`로 띄운 가짜 서버. 받은 요청 본문과 헤더를 기록하고, 응답(벡터, 상태 코드, 지연)을 테스트가 정한다. 실제 API는 부르지 않는다.
- 테스트마다 워커가 쓰는 표와 그 위 행을 `TRUNCATE … RESTART IDENTITY CASCADE`로 비운다(`page_images`를 `page_sentences`·`review_drafts`·`highlights`가 참조한다).
- 데이터 넣기 도우미: 사용자 → 책 → 세션 → 사진 → 문장(`highlights`) 순으로 최소 행을 만든다. `embed_highlight` 작업은 `ck_processing_jobs_target` 때문에 문장 행이 있어야 넣을 수 있다.
- 시간: 시계를 움직이지 않는다. "시간이 지난" 상황은 행의 `run_after`·`locked_until`을 `now() - interval`로 고쳐 만든다. 시각 기대값은 DB `now()` 기준 ±2초.
- 동시성: 스레드마다 연결 하나, `threading.Barrier`로 출발을 맞춘다.
- 표시 이름: `@pytest.mark.display("WRK-01 V1 …")`. `conftest.py`의 autouse 픽스처가 `record_xml_attribute("name", …)`로 JUnit testcase 이름을 이것으로 바꾼다. 서버 `@DisplayName`과 같은 "첫 단어 기능 ID, 다섯 단어 안에 V번호" 규칙.

### 도구 PR이 쓸 것

| 무엇 | 값 |
| --- | --- |
| 작업 디렉터리 | `worker/` |
| 준비 | `astral-sh/setup-uv`, `uv sync --locked` (Python은 `.python-version`) |
| 테스트 명령 | `uv run pytest --junitxml=build/test-results/TEST-worker.xml` |
| 린트 명령 | `uv run ruff check . && uv run ruff format --check .` |
| JUnit 결과 | `worker/build/test-results/TEST-*.xml` |
| 테스트 루트 | `worker/tests/` (준비 고치기 자리는 `worker/tests/support/`) |
| 표시 이름 출처(red_check) | 더한 줄의 `@pytest.mark.display("…")` |
| 채점 파일 후보 | `worker/tests/conftest.py`, `worker/tests/test_boundaries.py`(V25) |
| 의존성 파일 | `worker/pyproject.toml`의 `[project.dependencies]`·`[dependency-groups]`. spec `Dependencies:` 줄과 대조. `uv.lock`은 따라 바뀌어도 된다 |
| 서비스 | 러너의 Docker만(Testcontainers). 서비스 컨테이너는 쓰지 않는다. Voyage 키는 필요 없다(가짜 서버) |
| 돌릴 조건(paths) | `worker/`, `server/src/main/resources/db/migration/`(스키마가 바뀌면 워커도 깨질 수 있다), `worker-ci.yml` |
| 작업 폴더 흐름에서 고칠 수 있는 곳 | `worker/src/`, `worker/tests/`(채점 파일 빼고), `worker/pyproject.toml`, `worker/uv.lock` |

### 같이 고칠 문서

- `worker/CLAUDE.md`: ADR 0011·0012 "잠정"과 "채택 전에는 짜지 않는다" 지우기. 도구·명령어·폴더 절 더하기(이 spec을 가리킴). 결과 표에 `highlights` 임베딩 세 칸 더하기.
- `docs/open-questions.md` "워커 도구와 처리 규칙": Python 버전, 패키지 관리, 테스트·포맷 도구를 지운다. OCR 엔진, 영역→문장 규칙, 원문 검증 위치는 남긴다.
- `docs/work/README.md` "기능 ID 읽는 법": `WRK(워커)`. 폴더 도메인 설명에 이미 `worker`가 있다.
- `docs/dev/roadmap.md` 워커 절: "ADR 0011·0012가 채택되면" 문구를 지우고, "기반(큐·결과 저장 뼈대)" 줄을 더하고, `embed_highlight` 줄을 이 폴더로 가리킨다.
- `.env.example`: `VOYAGE_API_KEY=` 빈 줄.
- `docs/common/conventions.md` 사진 상태 그림: `processing → queued`가 이미 있다. 고칠 것 없음을 확인만 한다.

### 이미 나간 앱

- API를 바꾸지 않는다. 사진 상태 값은 photo-capture가 정한 일곱 개 안이다.
- 연관 있는 문장(MY-04)은 지금 늘 `[]`다. 이 폴더 뒤로 임베딩이 생긴 문장부터 채워진다. 앱은 고칠 것이 없다.

## Decisions

<!-- 읽음: .env.example, docker-compose.yml (환경 변수 이름과 컨테이너 이미지·명령을 맞추려고) -->
<!-- 읽음: server/src/main/resources/application.yml datasource 절, server/src/test/.../TestcontainersConfiguration.java 이미지 줄, 마이그레이션 `${` 검색 (테스트에서 마이그레이션을 그대로 적용할 수 있는지) -->
<!-- 읽음: scripts/queue_status.py roadmap_of (워커 절에 번호가 없을 때 동작), work/2026-11-05-review-look-back/docs spec 머리 (depends 겹침 확인) -->
<!-- 읽음(11-08): V8·V9·V11 마이그레이션, highlight-my-sentences spec "워커가 지킬 것"·임베딩 작업, ADR 0025, server job/domain/ProcessingJobRepository.java insertEmbedHighlight (ON CONFLICT … DO NOTHING) -->

| 무엇 | 고른 것 | 버린 것과 이유 |
| --- | --- | --- |
| 언어 | Python | Java(서버와 같은 언어): 표시 판별(OpenCV)은 사진을 보며 수십~수백 번 고쳐야 한다. Python은 numpy·노트북으로 바로 돌려 보고, 실험 코드를 그대로 운영 코드로 옮긴다. Java는 실험 뒤 다시 짜야 한다 |
| [위험: 시간] 임대·재시도 시각 | DB `now()`로 정하고 비교 | 주입한 워커 시계: 시험은 쉽지만 워커끼리 시계가 다르면 남의 임대를 일찍 뺏는다 (위험: 시간) |
| [위험: 작업유실·자원소모] 60초 넘는 분석 | 자식 프로세스에서 돌리고 제한 시간이 지나면 끝냄, `timeout` 실패 | 그대로 기다리기: 멈춘 분석이 워커 하나를 끝없이 묶는다. 스레드 제한: 파이썬 스레드는 강제로 끝낼 수 없다 (위험: 작업유실) |
| 결과 저장 범위 | 페이지 문장 쓰는 길(지우고 넣기)·사진 상태·`ocr_confidence`·작업 완료. 문장 내용은 `EmptyAnalyzer`가 비워 둔다 | 문장 저장도 분석 폴더로: 표(V9)와 읽는 쪽(review)이 이미 있고, 다시 가져감·다시 처리와 엮인 쓰기는 OCR 결과와 상관없이 지금 시험할 수 있다. 사람이 정함(11-08) |
| 다시 처리한 사진의 문장 | 완료 트랜잭션에서 그 사진의 행을 지우고 새로 넣기 | `ON CONFLICT (image_id, idx) DO UPDATE`: 문장 수가 줄면 옛 행이 남는다 |
| 분석 결과 검사 | 쓰기 전에 값 범위를 보고 `invalid_result` | 그대로 쓰기: 표에 값 제약이 없어 잘못된 표시 종류가 review까지 간다 |
| `embed_highlight` | 이 폴더에 넣음(WRK-06) | 다음 폴더로: 계약(V11, "워커가 지킬 것", ADR 0025)이 다 있고 실험이 필요 없다. 서버가 이미 작업을 넣고 있다. 큐를 처음부터 두 종류로 짜야 가져가기 SQL을 다시 고치지 않는다. 사람이 정함(11-08) |
| [위험: 동시성] 임베딩 재시도와 새 작업 | 같은 문장에 `queued` 작업이 있으면 재시도하지 않고 `done`, 유니크 위반도 같게 | 그대로 `queued`로: `ux_processing_jobs_embed_queued` 위반으로 실패 쓰기가 예외를 낸다. 기다리는 작업 지우기: 서버가 넣은 행을 워커가 지우게 된다 (위험: 동시성, 묻지 않음) |
| 임베딩 실행 | 부모 프로세스에서 HTTP 제한 시간만 | 자식 프로세스: HTTP 한 번이라 끝나지 않을 일이 없다. 띄우는 비용만 는다 |
| 지운 문장 | 가져갈 때 보고 Voyage를 부르지 않음 | 부르고 UPDATE 0행에 맡기기: 결과는 같지만 지운 문장의 글이 밖으로 나간다 |
| Voyage 호출 | `httpx` POST 한 번 | 공식 SDK `voyageai`: 호출 한 번에 비해 의존성이 많고(aiohttp·numpy 등), 자체 재시도가 큐 재시도와 겹친다 |
| [위험: 외부호출] 4xx 응답 | 다른 실패처럼 재시도 후 `failed` | 바로 `failed`: 키를 고친 뒤 다시 돌릴 길이 없다. 4번 호출 비용은 작다 (위험: 외부호출, 묻지 않음) |
| 다 쓴 것 끝내기 | 가져가기 트랜잭션 맨 앞에서 | 따로 감시 배치: ADR 0011이 "감시 배치는 따로 없다" |
| [위험: 데이터노출] `last_error`와 로그 | 정해진 종류 값만, 예외 메시지 안 씀 | 예외 메시지: S3·psycopg·HTTP 메시지에 키나 접속 정보, 문장 글이 실릴 수 있다 (위험: 데이터노출, 묻지 않음) |
| [위험: 자원소모] 큰 객체 | `HEAD`의 크기가 `photo-max-bytes`를 넘으면 받지 않고 `too_large` | 서버가 서명에 길이를 넣으니 믿기: 저장소가 서명을 덜 지키면 워커가 큰 파일을 메모리에 올린다 (위험: 자원소모, 묻지 않음) |
| 실패 뒤 사진 상태 | 재시도면 `queued`, 끝이면 `failed` | `processing`에 두기: `conventions.md` 그림의 `processing → queued`와 어긋난다 |
| Python 버전 | 3.12 | 3.13: OpenCV·OCR 휠이 아직 3.12를 먼저 낸다. scripts CI도 3.12 |
| 패키지 관리 | uv, `pyproject.toml` + `uv.lock` | pip + requirements: 잠금 파일이 없다. Poetry: 느리고 CI 준비가 길다 |
| 테스트·린트 | pytest, ruff(검사·포맷) | unittest: 픽스처·파라미터가 불편하다. black + flake8: ruff 하나로 된다. 타입 검사(mypy)는 Deferred |
| DB 접근 | psycopg 3, SQL을 `jobs.py`에 직접 | SQLAlchemy: 스키마를 서버가 소유해 ORM 모델이 이중 정의가 된다. asyncpg: 한 번에 작업 하나라 비동기가 필요 없다 |
| 벡터 넘기기 | `'[x,y,…]'::vector` 글로 넘김 | `pgvector` 파이썬 패키지: 쓰기 한 곳뿐이라 더할 이유가 없다 |
| 저장소 | boto3 (S3 API만, ADR 0018) | minio-py: SeaweedFS·운영 S3 모두 boto3가 표준이다 |
| 설정 | 표준 라이브러리 `dataclass` + `os.environ`, `.env`는 `uv run --env-file` | pydantic-settings·python-dotenv: 열몇 개라 더할 이유가 없다 |
| 테스트 DB 스키마 | 서버 마이그레이션 SQL을 버전 순으로 그대로 적용 | Flyway 컨테이너: 이미지가 하나 더 늘고 느리다. 마이그레이션에 자리표시자(`${`)가 없어 그대로 된다. 워커용 스키마 사본: 서버와 어긋난다 |
| 테스트 이름 | `pytest.mark.display` + `record_xml_attribute("name")` | 함수 이름에 ID: 공백이 없어 `ship_check`의 단어 규칙에 안 맞는다. 파라미터 id: 이름이 `test_x[…]`로 시작한다 |
| 기능 ID | `WRK`(intent) | — |

- Dependencies: `psycopg[binary]` (PostgreSQL 드라이버. 비교: asyncpg, SQLAlchemy), `boto3` (S3 공식 SDK. 비교: minio-py), `httpx` (Voyage HTTP 호출, 제한 시간 설정. 비교: `voyageai` SDK, 표준 `urllib`), 개발 그룹 `pytest`, `testcontainers[postgres]` (서버와 같은 방식의 실제 DB·저장소 컨테이너. 비교: CI 서비스 컨테이너는 로컬과 달라진다), `ruff`

## Verify

모두 실제 PostgreSQL·SeaweedFS 컨테이너와 가짜 Voyage 서버로 확인한다. 시각은 DB `now()` 기준 ±2초. "다른 워커"는 같은 DB에 연결한 두 번째 `JobQueue`다.

- 가져가기 (WRK-01)
  - V1 `queued`, `run_after` 1초 전인 작업 → 가져감: 작업 `processing`, `attempts: 1`, `locked_until = now() + 60초`, 사진 `processing` / `run_after` 1분 뒤 → 가져가지 않음, 작업 `queued`·`attempts: 0`, 사진 `queued`
  - V2 `processing`, `locked_until` 1초 전, `attempts: 2` → 가져감, `attempts: 3`, `locked_until = now() + 60초` / `locked_until` 1분 뒤 → 가져가지 않음, `attempts: 2` 그대로
  - V3 `queued` 작업 1개에 다섯 연결이 동시에 가져가기 × 20회 → 매번 정확히 하나만 받고 `attempts: 1` / 작업 5개면 → 다섯이 서로 다른 작업을 받음
  - V4 `processing`, `locked_until` 지남, `attempts: 4` → 가져가지 않고 작업 `failed`·`last_error: lease_expired`, 사진 `failed` / `attempts: 3` → 가져감, `attempts: 4`
  - V5 `done`·`failed` 작업과 `registered` 사진만 있음 → 아무것도 가져가지 않음, 행 그대로
  - V27 `processing`, `attempts: 4`, `locked_until` 1분 뒤 → `failed`로 바꾸지 않음, 작업·사진 `processing` 그대로 / 대조는 V4
  - V28 `run_after`가 1분 전인 `embed_highlight`와 10초 전인 `analyze_photo`가 `queued` → 첫 가져가기는 `embed_highlight`(`highlight_id`, 보이는 글, `text_version`을 받음), 사진은 `queued` 그대로 / 두 번째는 `analyze_photo`
  - V29 `run_after`가 1분 전·10초 전인 `queued` 두 건 → 1분 전 것을 먼저 가져감 / `run_after`가 같으면 `id`가 작은 쪽
  - V43 `embed_highlight`, `processing`, `locked_until` 지남, `attempts: 4` → 작업 `failed`·`lease_expired`, 어느 사진의 상태도 바뀌지 않음
- 완료 쓰기 (WRK-02)
  - V6 가져간 뒤 분석기가 `ocr_confidence: 0.9` → 작업 `done`·`locked_until: null`, 사진 `ready`·`ocr_confidence: 0.9`
  - V7 가져간 뒤 다른 워커가 같은 작업을 다시 가져감(`locked_until`을 과거로 고친 뒤) → 첫 워커의 완료 쓰기 0행: 작업 `processing`·`attempts: 2`, 사진 `processing`·`ocr_confidence: null`, `page_sentences` 행 없음(분석기는 문장 2개를 냄) / 대조는 V6
  - V8 가져간 뒤 작업 행이 지워짐(다시 찍기·책 지우기 흉내) → 쓰기 없음, 예외 없이 다음 가져가기로 감, 사진 행 그대로
  - V9 완료 트랜잭션의 사진 쓰기에서 예외 주입 → 작업도 `processing` 그대로(`done` 아님), `page_sentences` 행 없음 / 주입 없음 → V6
  - V33 분석기가 문장 3개(0번 `llm_rank: 1`, 1번 `highlighter`·묶음 1·`opencv`, 2번 표시 없음)를 냄 → `page_sentences` 3행, `idx` 0·1·2, 칸 값이 낸 값과 같음, 사진 `ready`
  - V34 그 사진에 옛 문장 5행이 있음(임대가 끝나 다시 처리) → 새 문장 2행만 남음 / 다른 사진의 문장 행은 그대로
  - V35 `llm_rank: 5`, 두 문장에 `llm_rank: 1`, `mark_type: circle`, `mark_detected_by: foo`, `mark_type`만 있고 `mark_group` null, `mark_group`만 있고 나머지 둘 null, 빈 `raw_text` 각각 → `invalid_result`, 작업 `queued`, 문장 행 없음 / `llm_rank` 1~4가 하나씩인 결과와 V33 → 통과
- 재시도·실패 (WRK-03)
  - V10 분석기 예외, `attempts` 1·2·3 → 각각 작업 `queued`, `run_after = now() + 30초·2분·10분`, `locked_until: null`, `last_error: analyzer_error`, 사진 `queued`
  - V11 `attempts: 4`에서 실패 → 작업 `failed`, 사진 `failed` / `attempts: 3` → `queued`
  - V30 실패 쓰기의 사진 UPDATE에서 예외 주입 → 작업 `status`·`run_after`·`last_error`·`locked_until` 그대로 / 주입 없음 → V10
  - V12 다른 워커가 다시 가져간 뒤 첫 워커가 실패 쓰기 → 0행: 작업 `processing`·`attempts: 2`, `last_error` 비어 있음
  - V13 매번 실패하는 분석기로 작업 하나를, 매번 `run_after`를 과거로 당기며 처리 반복 → 분석기는 정확히 4번 불리고 작업·사진 `failed`, 다섯 번째 가져가기는 빈손
  - V14 제한 시간 1초, 3초 자는 분석기 → 2초 안에 `timeout`으로 실패 쓰기, 자식 프로세스가 남지 않음, `ocr_confidence: null` / 0.1초 분석기 → `done`
  - V31 `SIGTERM`을 무시하는 분석기, 제한 시간 1초 → 3초 안에 `timeout`으로 실패 쓰기, 자식 프로세스가 남지 않음
  - V15 분석 자식이 `os._exit(1)`로 죽음 → `analyzer_crashed`로 실패 쓰기, 워커는 다음 작업을 처리함
- 사진 읽기 (WRK-04)
  - V16 저장소에 올린 바이트 → 분석기가 받은 바이트의 sha256이 같음
  - V17 `storage_key`에 파일 없음 → `storage_not_found`, 작업 `queued` / 대조는 V16
  - V18 `S3_ENDPOINT`가 닫힌 포트 → `storage_error`, 작업 `queued`, 처리 한 번이 `WORKER_STORAGE_TIMEOUT_SECONDS` + 2초 안에 끝남
  - V19 `WORKER_PHOTO_MAX_BYTES: 1000`에 1001바이트 객체 → 받지 않고 `too_large`(GET 요청 없음) / 1000바이트 → `done`
- 실행·설정 (WRK-05)
  - V20 `WORKER_JOB_LEASE_SECONDS: 10` → `locked_until = now() + 10초` / `WORKER_RETRY_DELAYS_SECONDS: 5,6,7` → 첫 실패 `run_after = now() + 5초`
  - V21 `S3_ACCESS_KEY` 없음 → 종료 코드 2, 출력에 변수 이름 있음 / `VOYAGE_API_KEY` 없음 → 종료 코드 2 / `WORKER_MAX_ATTEMPTS: 4`에 간격 2개 → 종료 코드 2 / `WORKER_EMBED_TIMEOUT_SECONDS: 60`에 임대 60 → 종료 코드 2 / `S3_SECRET_KEY`·`VOYAGE_API_KEY` 값이 출력에 없음
  - V32 `WORKER_MAX_ATTEMPTS: abc` → 종료 코드 2, 출력에 변수 이름은 있고 `abc`는 없음 / 올바른 값 → 시작함
  - V22 큐가 빈 채 실행, `WORKER_IDLE_SLEEP_SECONDS: 0.2` → 분석기 안 불림. 0.5초 뒤 작업을 넣으면 2초 안에 `done`
  - V23 2초 걸리는 분석 중 `SIGTERM`(큐에 작업 하나 더) → 처리 중인 작업은 `done`, 종료 코드 0, 두 번째 작업 `queued`·`attempts: 0`
  - V50 큐가 빈 채 `WORKER_IDLE_SLEEP_SECONDS: 30`으로 쉬는 중 `SIGTERM` → 3초 안에 종료 코드 0
  - V24 DB 연결이 한 번 실패하는 연결 공급자 → 프로세스가 죽지 않고 다음 반복에서 작업을 `done`으로
- 임베딩 (WRK-06)
  - V36 `text: "가나다"`, `text_version: 1`인 문장의 작업 → 가짜 Voyage가 받은 본문은 `input: ["가나다"]`·`model: voyage-3.5-lite`뿐, 헤더 `Bearer <키>` / 문장 `embedding` 1024개 값이 응답과 같음, `embedding_model: voyage-3.5-lite`, `embedded_text_version: 1`, 작업 `done`
  - V37 `edited_text: "고친 글"`이 있음 → 보낸 `input`은 `["고친 글"]` / 없음 → V36
  - V38 (위험: 동시성) Voyage가 응답하기 전에 문장을 고치고 새 `queued` 작업을 넣음(`text_version: 2`) → 문장 `embedding: null`, 작업 `done` / 이어서 워커가 새 작업을 처리 → 보낸 `input`은 고친 글, `embedded_text_version: 2` / 고치지 않음 → V36
  - V39 가져가기 전에 문장이 지워짐(`deleted_at`) → 가짜 Voyage가 받은 요청 0건, 작업 `done`, `embedding: null` / 처리 중에 지워짐 → 요청 1건, `embedding: null`, 작업 `done`
  - V40 가짜 Voyage가 500 / 401 / 512개 벡터 / 200인데 `data: []` / 200인데 JSON 아님 각각 → `embedding_error`, 작업 `queued`·`run_after = now() + 30초`, `embedding: null` / `attempts` 2·3에서 실패 → `run_after = now() + 2분·10분` / 200·1024개 → V36
  - V41 `WORKER_EMBED_TIMEOUT_SECONDS: 1`, 3초 늦는 가짜 Voyage → 2초 안에 `embedding_timeout`, 작업 `queued`
  - V42 (위험: 동시성) 작업 A를 가져간 뒤 같은 문장에 `queued` 작업 B를 넣음, Voyage 500 → 예외 없음, A `done`, B `queued` 그대로, 워커가 다음 가져가기로 B를 처리함 / B 없음 → A `queued`(V40)
  - V49 (위험: 동시성) 재시도 UPDATE의 조건 검사 뒤, UPDATE 직전에 같은 문장의 `queued` 작업 B를 넣어 유니크 위반(`23505`)이 나게 주입 → 예외 없음, A `done`, B `queued` 그대로
  - V44 `attempts: 4`의 임베딩 실패 → 작업 `failed`, 같은 문장의 `queued` 작업이 있어도 그대로
  - V46 `embed_highlight`를 가져간 뒤 다른 워커가 다시 가져감(`locked_until`을 과거로 고친 뒤) → 첫 워커의 완료 쓰기·실패 쓰기 모두 0행: 작업 `processing`·`attempts: 2`, 문장 `embedding: null`·`embedded_text_version: null`, `last_error` 비어 있음 / 대조는 V36
  - V47 완료 트랜잭션의 `highlights` UPDATE에서 예외 주입 → 작업 `processing` 그대로(`done` 아님), `embedding: null` / 주입 없음 → V36
  - V48 `embed_highlight`를 가져간 뒤 작업 행이 지워짐(문장 행 삭제의 CASCADE 흉내) → 쓰기 0행, 예외 없이 다음 가져가기로 감 / 대조는 V36
- 경계·로그
  - V25 `src/` 안의 SQL이 쓰는(`INSERT`·`UPDATE`·`DELETE`) 표는 `processing_jobs`·`page_images`·`page_sentences`·`highlights`뿐이고, `highlights`에 쓰는 칸은 `embedding`·`embedding_model`·`embedded_text_version`뿐이다(ADR 0012, 소스 검사) / 시험용으로 `UPDATE reading_sessions`, `UPDATE highlights SET text`를 넣은 문자열 → 검사가 잡음
  - V26 분석기가 메시지 `SECRET-BODY-123`인 예외를 냄 → `last_error`는 `analyzer_error`, 로그(caplog) 어디에도 `SECRET-BODY-123`과 사진 바이트가 없음, 로그에 작업 ID·사진 ID·시도 번호가 있음
  - V45 문장 글 `SECRET-SENTENCE-9`, 가짜 Voyage가 본문에 그 글을 담은 500 → 로그·`last_error` 어디에도 `SECRET-SENTENCE-9`와 `VOYAGE_API_KEY` 값이 없음, 로그에 작업 ID·문장 ID가 있음

## Deferred

- 문장 내용(OCR·표시 판별·LLM 추천과 원문 검증), `low_ocr` 판정(P-REV-03): 워커 분석 폴더. 이 폴더의 `Analyzer`·`Sentence`를 채운다
- 한국어 문장 짝 20개로 임베딩 품질 확인(ADR 0025): 실제 키가 필요한 실험이라 `dev/experiments.md`. 나쁘면 `bge-m3`로 바꾸고 `embedding_model`로 옛 행을 다시 만든다
- 모델을 바꿀 때 모든 문장 다시 임베딩: 그때 서버가 작업을 넣는다
- CI(`worker-ci.yml`)와 `ship_check`·`queue_status`·`red_check`의 워커 지원: 이 spec의 "도구 PR이 쓸 것"으로 폴더 없는 도구 PR. 그 전에는 `queue_status`가 이 폴더를 `skipped`로 보므로, 도구 PR을 먼저 머지하거나 이 폴더를 `/slice`로 바로 돌린다
- 작업마다 자식 프로세스를 새로 띄우는 비용: OCR 모델을 올리는 분석기가 생겨 느려지면 상주 자식 프로세스로 바꾼다
- 타입 검사(mypy·pyright): 코드가 늘면
- 배포(컨테이너 이미지, 운영 실행, 프로세스 수): 배포 단계
- 늦게 끝났지만 아무도 다시 가져가지 않은 작업의 결과: 지금은 시도 번호만 보므로 임대가 지났어도 쓴다(ADR 0011 그대로). 제한 시간이 임대보다 짧아 드물다
