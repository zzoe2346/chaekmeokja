# 4. 사진 업로드와 작업 큐 (CAP-04~06, P-CAP-03·04, P-JOB-01·02)

> 이 단계는 포트폴리오의 핵심이라 **설계는 내가 한다.** 바로 구현하지 말고, 아래 질문에 대한 선택지와 장단점을 먼저 정리해 줘. 내가 결정을 적어 주면 그때 구현을 시작해.

## 범위

- `POST /sessions/{id}/photos` (Idempotency-Key, presigned PUT URL 발급, `replacesPhotoId`, 끝난 세션에 늦게 온 사진 받기 — CAP-05, `dev/api/session-capture.md`)
- `PATCH /photos/{photoId}` (쪽수, CAP-06)
- `POST /photos/{photoId}/uploaded` (저장소에 파일 확인 → 같은 트랜잭션에서 작업 등록)
- `IDEMPOTENCY_KEYS`, `page_images`(`idempotency_key` 포함), `processing_jobs`(`job_type`, `locked_until` 포함) 테이블
- `JobQueue` 인터페이스 + PostgreSQL 구현(`FOR UPDATE SKIP LOCKED`)
- 워커는 아직 없으니, 큐에서 작업을 가져가 상태만 바꾸는 **테스트용 가짜 워커**

## 내가 결정할 질문 (선택지와 장단점을 보여 줘)

1. ~~멱등성 키 저장~~ → 정함: [ADR 0010](../dev/decisions/0010-idempotency.md)
2. (잠정 [ADR 0011](../dev/decisions/0011-job-queue-lease.md), 확정 필요) 작업 가져가기 쿼리: `SKIP LOCKED` + `run_after`, 한 번에 몇 개, 가져간 작업의 타임아웃(P-JOB-01 60초)을 어떻게 감지할지(lease/heartbeat)
3. (잠정 ADR 0011, 확정 필요) 재시도: 최대 3회, 간격 늘리기(지수 백오프 값), 최종 실패 시 사진 상태
4. (잠정 [ADR 0012](../dev/decisions/0012-worker-writes-db.md), 확정 필요) 워커와 서버 경계: 워커가 결과를 DB에 직접 쓸지, 서버 내부 API로 보낼지
5. 다시 찍기 교체 시점: 새 사진 분석이 끝날 때 이전 사진을 `replaced`로 바꾸고 그 결과를 지우는 트랜잭션(무엇을 남기고 지울지는 `docs/dev/api/session-capture.md`)

## 테스트 아이디어

- 같은 Idempotency-Key로 두 번 → 같은 photoId, 새 업로드 주소. 며칠 뒤 다시 와도 같은 photoId(ADR 0010)
- 같은 키가 처리 중에 또 오면 409 `IDEMPOTENCY_IN_PROGRESS`, 같은 키에 다른 본문이면 422 `IDEMPOTENCY_KEY_REUSED`
- 워커 2개가 동시에 가져가도 같은 작업을 두 번 처리하지 않음
- 타임아웃된 작업이 다시 큐로 돌아옴
- 50장 초과 → 409 `PHOTO_LIMIT_REACHED`
- CAP-05 사진 0장으로 `done`이 된 세션에 사진 → 받고 `reviewing`으로, `review/complete`를 마친 세션 → 409 `SESSION_CLOSED`
