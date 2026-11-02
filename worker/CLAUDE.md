# worker/CLAUDE.md — Python 분석 워커

루트 `CLAUDE.md`에 더해, `worker/`에서 일할 때 지키는 규칙입니다. 아직 코드가 없고, 정하지 않은 것이 많은 영역입니다.

## 하는 일

찍은 사진 한 장마다:

1. OCR로 페이지 문장 목록을 만든다.
2. 형광펜·밑줄 친 문장을 찾는다. 규칙 기반(OpenCV)이 먼저, 애매하면 멀티모달 LLM([ADR 0002](../docs/dev/decisions/0002-mark-detection-rule-first.md)). 1차 지원은 형광펜과 진한 펜 밑줄([ADR 0003](../docs/dev/decisions/0003-mvp-mark-scope.md)).
3. LLM으로 페이지의 핵심 문장을 순위대로 최대 4개 고른다. **표시 정보를 주지 않는다**([ADR 0007](../docs/dev/decisions/0007-recommend-without-marks.md)).

문장 임베딩도 워커가 만든다(`docs/common/architecture.md` 구성도).

## 서버와의 경계

- 서버와는 PostgreSQL 작업 큐와 테이블로만 통신한다([ADR 0004](../docs/dev/decisions/0004-db-job-queue.md)).
- **스키마는 서버의 Flyway가 소유한다.** 워커는 마이그레이션을 만들지 않는다. 테이블이 더 필요하면 서버 쪽 작업으로 요청한다.
- 작업을 가져가는 방식, 재시도, 타임아웃은 사람이 설계하는 영역이다. 정책 값은 `docs/common/architecture.md` "작업 처리 정책"(P-JOB-01~03).
- **결과는 DB에 직접 쓴다**([ADR 0012](../docs/dev/decisions/0012-worker-writes-db.md), 잠정): 페이지 문장(`page_sentences`, 표시 종류·묶음 번호 포함), 사진 상태(`page_images`), 작업 완료(`processing_jobs`)를 한 트랜잭션으로. 가져가기·재시도는 [ADR 0011](../docs/dev/decisions/0011-job-queue-lease.md)(잠정). 두 ADR이 "채택"이 되기 전에는 결과 저장·큐 코드를 짜지 않는다.

## 규칙

- LLM이 고른 문장이 OCR 원문에 있는지 검증한다(ADR 0002, 지어낸 문장 방지). 검증을 워커와 서버 중 어디서 하는지, 걸린 문장을 어떻게 처리하는지는 아직 정하지 않았다.
- LLM 호출에는 프롬프트 버전을 남긴다(`llm_prompt_version`).
- LLM이 실패해도 문장 목록과 표시 판별 결과는 저장한다. 추천만 빈다(P-JOB-03).
- 사진 이미지, 문장 본문을 로그에 남기지 않는다. 사진 ID와 숫자만.
- 실험 결과(OCR 엔진 비교, 판별 정확도, 추천 일치율)는 `docs/dev/experiments.md`에 기록한다.

## 아직 정하지 않은 것

워커 쪽 미정 항목(도구, OCR 엔진, 영역→문장 규칙, 임베딩 모델)은 [`docs/open-questions.md`](../docs/open-questions.md) "개발"에 있다. 정하기 전에 쓰게 되면 먼저 묻는다.
