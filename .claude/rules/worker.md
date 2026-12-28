---
paths:
  - "worker/**"
---

# 워커 (Python 분석 워커)

루트 `CLAUDE.md`에 더해, `worker/`에서 일할 때 지키는 규칙이다. 테스트는 `worker-tests.md`, 위험 신호는 `risk.md`. 큐와 결과 저장은 `src/chaekmeokja_worker/`, 사진에서 문장을 만드는 분석(문장 나누기, 표시 판별, 추천)은 그 안의 `analysis/`에 있다.

## 하는 일

찍은 사진 한 장마다:

1. 앱이 보낸 OCR(`client_ocr`)을 읽어 페이지 문장 목록을 만든다. 못 쓰면 Vision(macOS, `WORKER_VISION_FALLBACK`) 또는 `low_ocr`(ADR 0032).
2. 형광펜·밑줄 친 문장을 찾는다. 기본 분석기는 규칙(OpenCV)만 쓴다. 애매한 것을 LLM으로 넘기는 단계(ADR 0002)는 아직 없다. 1차 지원은 형광펜과 진한 펜 밑줄(ADR 0003).
3. 추천 순위는 분석에서 고르지 않는다(분석 중 LLM 호출 없음). 사용자가 되짚어 보기에서 "AI 추천 받기"를 누르면 서버가 사진의 `rank_status`를 `pending`으로 하고 `rank_photo` 작업을 넣는다. 워커가 LLM으로 페이지의 핵심 문장을 순위대로 최대 4개 골라 채운 뒤 `done`으로 바꾼다. **표시 정보를 주지 않는다**(ADR 0007). 고른 순위와 프롬프트 버전은 `page_sentences`에 남기고, 서버가 그 순위에서 표시한 문장과 겹치는 것을 빼고 위에서부터 정한 수만큼 추천으로 준다(서버 `review-recommended-max`). 키가 없거나 마지막 시도까지 실패하면 순위 없이 `done`.

문장 임베딩도 워커가 만든다(`embed_highlight` 작업).

## 서버와의 경계

- 서버와는 PostgreSQL 작업 큐와 테이블로만 통신한다(ADR 0004).
- **스키마는 서버의 Flyway가 소유한다.** 워커는 마이그레이션을 만들지 않는다. 테이블이 더 필요하면 서버 쪽 작업으로 요청한다.
- 작업 처리 정책: 분석 작업은 제한 시간을 넘으면 실패로 보고 재시도한다. 횟수를 다 쓰면 사진을 `failed`로 쓰고, 앱은 `low_ocr`와 같은 "못 읽은 사진" 화면을 보인다.
- **결과는 DB에 직접 쓴다**(ADR 0012). 가져가기·재시도는 ADR 0011. 한 작업의 결과와 작업 완료는 한 트랜잭션으로 쓰고, 시도 번호(`attempts`)가 내 것일 때만 쓴다.

| 작업 | 쓰는 표와 칸 |
| --- | --- |
| `analyze_photo` | 페이지 문장(`page_sentences`, 표시 종류·묶음 번호 포함), 사진 상태·`ocr_confidence`(`page_images`), 작업(`processing_jobs`) |
| `rank_photo` | 그 사진 `page_sentences`의 `llm_rank`·`llm_prompt_version`, 사진의 `rank_status`(`page_images`), 작업(`processing_jobs`) |
| `embed_highlight` | `highlights`의 `embedding`·`embedding_model`·`embedded_text_version`만, 작업(`processing_jobs`) |

- 이 밖의 표나 칸에 쓰지 않는다. `tests/test_boundaries.py`가 `src/`의 SQL을 검사한다.

## 규칙

- LLM이 고른 문장이 OCR 원문에 있는지 검증한다(ADR 0002, 지어낸 문장 방지). LLM에게는 문장 번호만 받고, 범위 밖이거나 겹친 번호는 `analysis/llm.py`가 버린다.
- LLM 호출에는 프롬프트 버전을 남긴다(`llm_prompt_version`).
- LLM이 실패해도 문장 목록과 표시 판별 결과는 저장한다. 추천만 빈다.
- 사진 이미지, 문장 본문을 로그에 남기지 않는다. 사진 ID와 숫자만.
- 외부(Anthropic, Voyage)로 보내는 것을 바꾸면 처리방침 `site/privacy.html`의 AI 절(`<section id="ai">`)을 같은 PR에서 고친다. 처리방침은 "문장 글자만, 사진 파일은 보내지 않음"이다. 사진을 보내는 `LlmPickAnalyzer`는 운영 기본값(`RuleFirstAnalyzer`)으로 두지 않는다.
- 실험 결과(OCR 엔진 비교, 판별 정확도, 추천 일치율)는 그 값을 바꾸는 PR 본문에 남긴다. 실험으로 고른 값과 근거는 그 값을 쓰는 코드의 머리말·주석에(예: `marks.py`), 회귀 사진과 정답은 `tests/fixtures/`에 둔다.

## 도구와 명령어

Python 3.12(`.python-version`), 패키지 관리 uv(`pyproject.toml` + `uv.lock`), 테스트 pytest, 린트·포맷 ruff.

```bash
cd worker
uv sync                                              # 의존성 설치
uv run ruff check . && uv run ruff format --check .  # 린트·포맷 검사
uv run pytest                                        # 테스트 (Docker 필요: Testcontainers가 PostgreSQL·SeaweedFS를 띄운다)
uv run --env-file ../.env python -m chaekmeokja_worker  # 실행
```

- SQL은 `jobs.py`에만 둔다. 시각은 DB `now()`로 정하고 비교한다(워커 시계를 쓰지 않는다).
- 정책 값(임대, 재시도 간격, 최대 횟수, 제한 시간)은 환경 변수에서 읽는다(`config.py`). 분석과 추천만 쓰는 값은 `analysis/`가 읽는다.
- 의존성: `pyproject.toml`의 `[project] dependencies`와 `[dependency-groups]`에 더한 패키지는 PR에 이유를 적는다(`pyproject.toml`을 고치면 block).

## 폴더

- 분석기를 고르는 법은 `src/chaekmeokja_worker/analysis/analyzers.py` 머리말.

## 아직 정하지 않은 것

GitHub Issues에 있다. 정하지 않은 것을 쓰게 되면 먼저 묻는다.
