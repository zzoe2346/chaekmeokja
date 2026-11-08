# Plan: 워커 기반, 작업 큐 가져가기와 결과 저장 뼈대

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- `worker/`에는 `CLAUDE.md`만 있다. 서버는 `processing_jobs`·`page_images`(V8), `page_sentences`(V9), `highlights.embedding`·`text_version`·`processing_jobs.highlight_id`(V11)를 만들었고 `analyze_photo`·`embed_highlight` 작업을 넣는다.
- 도구 PR #174(머지됨)가 `worker-ci.yml`과 `ship_check`·`red_check`·`queue_status`의 워커 지원을 더했다. `worker/pyproject.toml`이 없으면 `worker-test`를 건너뛰므로, 실제 uv·Testcontainers 실행은 단위 1 PR에서 처음 확인된다.
- 열린 관련 PR 없음. 먼저 머지돼야 하는 PR 없음.

## Shape

- 폴더: spec "폴더" 그대로(`worker/src/chaekmeokja_worker/`, `worker/tests/`). 스키마는 만들지 않는다. 테스트는 서버 `V*.sql`을 버전 순으로 적용한다.
- `config.Settings`(frozen dataclass, `from_env()`), `jobs.JobQueue`: `claim()` → `ClaimedJob | None`, `complete_analyze(job, result)`, `complete_embed(job, vector)`, `fail(job, kind)`. SQL은 `jobs.py`에만.
- `storage.PhotoStorage.get(key)`, `analyzer`: `Analyzer`·`AnalysisResult`·`Sentence`·`EmptyAnalyzer`·`validate(result)`·`run_in_child(analyzer, image, timeout)`, `embedder.Embedder.embed(text)`, `worker.Worker.process_one()` → 처리했으면 True.
- `__main__`: 설정 오류면 종료 코드 2, 반복, `SIGTERM`·`SIGINT`.
- 테스트 바탕(단위 1에서 `test-writer`가 만든다): `conftest.py`(컨테이너, 스키마, TRUNCATE, `display` 표시 이름, 채점 파일), `support/`(데이터 넣기, 시험용 분석기, 가짜 Voyage 서버), `test_boundaries.py`(V25, 채점 파일).
- 의존성은 spec `Dependencies:` 그대로, 쓰는 단위에서 더한다: 1 `psycopg[binary]`·`pytest`·`testcontainers[postgres]`·`ruff`, 2 `boto3`, 4 `httpx`.

## Verify

- 전체: `cd worker && uv run ruff check . && uv run ruff format --check . && uv run pytest`
- 단위별: `uv run pytest <파일>`(파일 이름은 test-writer가 정하면 그것을 따른다). 단위 1 `tests/test_claim.py tests/test_boundaries.py`, 2 `tests/test_complete.py tests/test_storage.py`, 3 `tests/test_failure.py`, 4 `tests/test_embed.py`, 5 `tests/test_main.py`

## Units

### 1. 올라간 작업을 하나씩 임대로 가져간다
- Branch: worker-claim
- Depends on: none
- Done when: WRK-01, WRK-03(임대가 끝났는데 다 쓴 작업을 끝내기), 도구 항목(intent 표 아래 첫 줄), 문서 항목(intent 표 아래 둘째 줄)
- Tests: V1, V2, V3, V4, V5, V25, V27, V28, V29, V43
- Touches: worker 프로젝트(`pyproject.toml`·`uv.lock`·`.python-version`), config, jobs(claim), 테스트 바탕(conftest·support·boundaries). 모듈 밖: `worker/CLAUDE.md`, `docs/open-questions.md`, `docs/work/README.md`, `docs/dev/roadmap.md`, `.env.example`(spec "같이 고칠 문서")
- Risk: 동시성, 작업유실, 시간
- Size: M

### 2. 사진을 읽어 분석하고 결과를 저장한다
- Branch: worker-analyze-complete
- Depends on: 1
- Done when: WRK-02, WRK-04(읽어서 넘기기)
- Tests: V6, V7, V8, V9, V16, V33, V34
- Touches: storage, analyzer(자식 프로세스에서 성공 경로), jobs(complete_analyze), worker(process_one의 analyze 갈래)
- Risk: 부분실패, 작업유실
- Size: M

### 3. 분석이 실패하면 다시 시도하고, 다 쓰면 끝낸다
- Branch: worker-analyze-failure
- Depends on: 2
- Done when: WRK-03, WRK-04(파일 없음·읽기 실패)
- Tests: V10, V11, V12, V13, V14, V15, V17, V18, V19, V20, V26, V30, V31, V35
- Touches: jobs(fail), analyzer(제한 시간·강제 종료·죽음·결과 검사), storage(크기·오류 종류), worker(실패 종류 고르기, 로그)
- Risk: 작업유실, 자원소모, 데이터노출, 시간
- Size: M

### 4. 남긴 문장의 임베딩을 만든다
- Branch: worker-embed
- Depends on: 3
- Done when: WRK-06
- Tests: V36, V37, V38, V39, V40, V41, V42, V44, V45, V46, V47, V48, V49
- Touches: embedder, jobs(complete_embed, embed 재시도의 기다리는 작업 조건), worker(process_one의 embed 갈래)
- Risk: 외부호출, 동시성, 데이터노출
- Size: M

### 5. 워커를 띄우면 설정대로 돌고 신호에 멈춘다
- Branch: worker-run-loop
- Depends on: 4
- Done when: WRK-05
- Tests: V21, V22, V23, V24, V32, V50
- Touches: `__main__`(반복·신호·재연결), config(시작 검사)
- Risk: 작업유실
- Size: S

## App-only

none

## Rejected

- 프로젝트 뼈대만 하는 단위를 맨 앞에: 혼자 테스트할 동작이 없고, `worker-ci`가 처음 도는 층이 비어 있게 된다
- 임베딩을 성공·실패 두 단위로: 단위 3의 `fail`이 작업 종류와 상관없이 쓰여, 임베딩 실패 Verify(V40)가 성공 단위에서 이미 통과한다
- 실행 반복을 임베딩보다 앞에: 가져가기가 처음부터 두 종류를 받으므로, 반복이 처리할 갈래가 없는 `embed_highlight`를 집게 된다

## Deferred

- spec Deferred 그대로(문장 내용 분석·`low_ocr`, 임베딩 품질 실험, 다시 임베딩, 상주 자식 프로세스, 타입 검사, 배포, 늦게 끝난 작업의 결과)
