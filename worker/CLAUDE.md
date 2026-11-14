# worker/CLAUDE.md — Python 분석 워커

루트 `CLAUDE.md`에 더해, `worker/`에서 일할 때 지키는 규칙입니다. 큐 가져가기와 결과 저장 뼈대는 [`worker-foundation` spec](../docs/work/2026-11-05-worker-foundation/spec.md)에 있고, 문장 내용을 만드는 분석(OCR, 표시 판별, 추천)은 아직 정하지 않은 것이 많습니다.

## 하는 일

찍은 사진 한 장마다:

1. 앱이 보낸 OCR(`client_ocr`)을 읽어 페이지 문장 목록을 만든다. 못 쓰면 Vision(macOS, `WORKER_VISION_FALLBACK`) 또는 `low_ocr`([ADR 0032](../docs/dev/decisions/0032-ocr-on-device.md)).
2. 형광펜·밑줄 친 문장을 찾는다. 규칙 기반(OpenCV)이 먼저, 애매하면 멀티모달 LLM([ADR 0002](../docs/dev/decisions/0002-mark-detection-rule-first.md)). 1차 지원은 형광펜과 진한 펜 밑줄([ADR 0003](../docs/dev/decisions/0003-mvp-mark-scope.md)).
3. LLM으로 페이지의 핵심 문장을 순위대로 최대 4개 고른다. **표시 정보를 주지 않는다**([ADR 0007](../docs/dev/decisions/0007-recommend-without-marks.md)).

문장 임베딩도 워커가 만든다(`docs/common/architecture.md` 구성도).

## 서버와의 경계

- 서버와는 PostgreSQL 작업 큐와 테이블로만 통신한다([ADR 0004](../docs/dev/decisions/0004-db-job-queue.md)).
- **스키마는 서버의 Flyway가 소유한다.** 워커는 마이그레이션을 만들지 않는다. 테이블이 더 필요하면 서버 쪽 작업으로 요청한다.
- 작업을 가져가는 방식, 재시도, 타임아웃의 정책 값은 `docs/common/architecture.md` "작업 처리 정책"(P-JOB-01~03).
- **결과는 DB에 직접 쓴다**([ADR 0012](../docs/dev/decisions/0012-worker-writes-db.md)). 가져가기·재시도는 [ADR 0011](../docs/dev/decisions/0011-job-queue-lease.md). 한 작업의 결과와 작업 완료는 한 트랜잭션으로 쓰고, 시도 번호(`attempts`)가 내 것일 때만 쓴다.

| 작업 | 쓰는 표와 칸 |
| --- | --- |
| `analyze_photo` | 페이지 문장(`page_sentences`, 표시 종류·묶음 번호 포함), 사진 상태·`ocr_confidence`(`page_images`), 작업(`processing_jobs`) |
| `embed_highlight` | `highlights`의 `embedding`·`embedding_model`·`embedded_text_version`만, 작업(`processing_jobs`) |

- 이 밖의 표나 칸에 쓰지 않는다. `tests/test_boundaries.py`가 `src/`의 SQL을 검사한다.

## 규칙

- LLM이 고른 문장이 OCR 원문에 있는지 검증한다(ADR 0002, 지어낸 문장 방지). 검증을 워커와 서버 중 어디서 하는지, 걸린 문장을 어떻게 처리하는지는 아직 정하지 않았다.
- LLM 호출에는 프롬프트 버전을 남긴다(`llm_prompt_version`).
- LLM이 실패해도 문장 목록과 표시 판별 결과는 저장한다. 추천만 빈다(P-JOB-03).
- 사진 이미지, 문장 본문을 로그에 남기지 않는다. 사진 ID와 숫자만.
- 외부(Anthropic, Voyage)로 보내는 것을 바꾸면 처리방침 `docs/legal/privacy.md`의 AI 절을 같은 PR에서 고친다. 처리방침은 "문장 글자만, 사진 파일은 보내지 않음"이다. 사진을 보내는 `LlmPickAnalyzer`는 운영 기본값(`RuleFirstAnalyzer`)으로 두지 않는다.
- 실험 결과(OCR 엔진 비교, 판별 정확도, 추천 일치율)는 `docs/dev/experiments.md`에 기록한다.

## 도구와 명령어

Python 3.12(`.python-version`), 패키지 관리 uv(`pyproject.toml` + `uv.lock`), 테스트 pytest, 린트·포맷 ruff. 고른 이유는 spec Decisions.

```bash
cd worker
uv sync                                              # 의존성 설치
uv run ruff check . && uv run ruff format --check .  # 린트·포맷 검사
uv run pytest                                        # 테스트 (Docker 필요: Testcontainers가 PostgreSQL·SeaweedFS를 띄운다)
uv run --env-file ../.env python -m chaekmeokja_worker  # 실행
```

- 테스트는 서버 마이그레이션 SQL을 그대로 적용한 실제 PostgreSQL로 돈다. 스키마 사본을 두지 않는다.
- 테스트 이름은 `@pytest.mark.display("<기능 ID> V<번호> <설명>")`(`docs/dev/testing.md` "Worker and iOS").
- SQL은 `jobs.py`에만 둔다. 시각은 DB `now()`로 정하고 비교한다(워커 시계를 쓰지 않는다).
- 정책 값(임대, 재시도 간격, 최대 횟수, 제한 시간)은 환경 변수에서 읽는다. 표는 spec "설정".

## 폴더

```
worker/
├── src/chaekmeokja_worker/   __main__(실행 반복), config, jobs(큐 SQL), storage, analyzer, embedder, worker(작업 하나 처리)
│   └── analysis/             실험 분석기(OCR·문장·표시·추천)와 비교 도구 compare. 고르는 법은 analyzers.py 머리말
└── tests/                    conftest.py(컨테이너·스키마, 채점 파일), support/(데이터 넣기), test_*.py
```

## 아직 정하지 않은 것

워커 쪽 미정 항목(원문 검증 위치)은 [`docs/open-questions.md`](../docs/open-questions.md) "개발"에 있다. 정하기 전에 쓰게 되면 먼저 묻는다.
