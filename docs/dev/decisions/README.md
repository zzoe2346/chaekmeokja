# 설계 결정 기록 (ADR)

대안을 비교해 고른 설계 결정을 한 파일에 하나씩 남깁니다. 면접에서 "왜 이렇게 했나"에 답하는 기록입니다.

- 기획 결정(동작, 정책 숫자)은 여기 쓰지 않고 `product/features/`의 완료 기준과 정책 표를 바로 고칩니다.
- 번호는 다시 쓰지 않습니다. 결정을 바꾸면 새 파일을 만들고, 옛 파일의 상태를 "대체됨(→ 새 번호)"으로 바꿉니다.
- 아직 정하지 않은 것은 [`../../open-questions.md`](../../open-questions.md)에 둡니다.

## 형식

```
# 0000. 제목
- 상태: 채택 | 대체됨(→ 0000) | 폐기
- 날짜: YYYY-MM-DD

## 맥락        무엇을 정해야 했나
## 결정        무엇을 골랐나
## 근거        왜 골랐나, 비교한 대안
## 대가와 재검토 조건
```

## 목록

| 번호 | 결정 | 상태 |
| --- | --- | --- |
| [0001](0001-ocr-on-server.md) | OCR은 서버에서 한다 | 채택 |
| [0002](0002-mark-detection-rule-first.md) | 표시 판별은 규칙 기반(OpenCV) 우선, 애매하면 멀티모달 LLM | 채택 |
| [0003](0003-mvp-mark-scope.md) | 1차 지원 표시는 형광펜과 진한 펜 밑줄 | 채택 |
| [0004](0004-db-job-queue.md) | 작업 큐는 PostgreSQL DB 큐 | 채택 |
| [0005](0005-process-on-capture.md) | 분석은 촬영 즉시 시작 | 채택 |
| [0006](0006-postgresql-pgvector.md) | 데이터베이스는 PostgreSQL + pgvector | 채택 |
| [0007](0007-recommend-without-marks.md) | 핵심 문장 추천은 표시 정보 없이 고르게 한다 | 채택 |
| [0008](0008-module-boundary-check.md) | 모듈 경계는 Spring Modulith와 ArchUnit 테스트로 검사한다 | 채택 |
| [0009](0009-spring-boot-4.md) | Spring Boot 4.1로 시작한다 | 채택 |
