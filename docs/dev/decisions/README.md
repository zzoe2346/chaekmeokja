# 설계 결정 기록 (ADR)

대안을 비교해 고른 설계 결정을 한 파일에 하나씩 남깁니다. 나중에 "왜 이렇게 했나"에 답하는 기록입니다.

- 기획 결정(동작, 정책 숫자)은 여기 쓰지 않고 작업 폴더의 `spec.md`에 씁니다(`../../work/README.md`).
- **잠정**은 방향은 정했지만 사람이 이해하고 설명할 수 있을 때까지 확정을 미룬 결정입니다. 구현은 잠정 ADR을 따르되, 그 영역을 구현하기 전에 "채택"으로 바꿉니다.
- 번호는 다시 쓰지 않습니다. 결정을 바꾸면 새 파일을 만들고, 옛 파일의 상태를 "대체됨(→ 새 번호)"으로 바꿉니다.
- 아직 정하지 않은 것은 [`../../open-questions.md`](../../open-questions.md)에 둡니다.

## 형식

```
# 0000. 제목
- 상태: 잠정 | 채택 | 대체됨(→ 0000) | 폐기
- 날짜: YYYY-MM-DD

## 맥락        무엇을 정해야 했나
## 결정        무엇을 골랐나
## 근거        왜 골랐나, 비교한 대안
## 대가와 재검토 조건
```

## 목록

| 번호 | 결정 | 상태 |
| --- | --- | --- |
| [0001](0001-ocr-on-server.md) | OCR은 서버에서 한다 | 대체됨(→ 0032) |
| [0002](0002-mark-detection-rule-first.md) | 표시 판별은 규칙 기반(OpenCV) 우선, 애매하면 멀티모달 LLM | 채택 |
| [0003](0003-mvp-mark-scope.md) | 1차 지원 표시는 형광펜과 진한 펜 밑줄 | 채택 |
| [0004](0004-db-job-queue.md) | 작업 큐는 PostgreSQL DB 큐 | 채택 |
| [0005](0005-process-on-capture.md) | 분석은 촬영 즉시 시작 | 채택 |
| [0006](0006-postgresql-pgvector.md) | 데이터베이스는 PostgreSQL + pgvector | 채택 |
| [0007](0007-recommend-without-marks.md) | 핵심 문장 추천은 표시 정보 없이 고르게 한다 | 채택 |
| [0008](0008-module-boundary-check.md) | 모듈 경계는 Spring Modulith와 ArchUnit 테스트로 검사한다 | 채택 |
| [0009](0009-spring-boot-4.md) | Spring Boot 4.1로 시작한다 | 채택 |
| [0010](0010-idempotency.md) | 멱등성은 (사용자, 엔드포인트, 꼬리표) 장부로, 사진 등록만 자원 재사용 | 채택 |
| [0011](0011-job-queue-lease.md) | 작업 큐는 임대 방식, 시도 번호로 쓰기 가림, 재시도 30초·2분·10분 | 채택 |
| [0012](0012-worker-writes-db.md) | 워커는 결과를 DB에 직접 쓴다 | 채택 |
| [0013](0013-review-complete-transaction.md) | 되짚어 보기 완료는 한 트랜잭션, 후속은 기록되는 이벤트 | 채택 |
| [0014](0014-action-suggestion-concurrency.md) | 해보기 제안은 "생성 중" 선점 + 자리 번호 유일 인덱스 | 채택 |
| [0018](0018-local-s3-seaweedfs.md) | 로컬 S3 호환 저장소는 SeaweedFS로 한다 | 채택 |
| [0025](0025-embedding-voyage.md) | 문장 임베딩은 Voyage `voyage-3.5-lite`, 1024차원 | 대체됨(→ 0034) |
| [0026](0026-review-push-apns.md) | 복습 푸시는 APNs를 JDK HttpClient로 직접, 보내기 전 선점으로 최대 한 번 | 채택 |
| [0027](0027-ios-minimum-26.md) | 최소 iOS는 26.0 | 채택 |
| [0028](0028-ios-project-and-packages.md) | iOS 프로젝트는 기본 .xcodeproj와 동기화 폴더, 로컬 패키지 DesignSystem·APIClient | 채택 |
| [0029](0029-ios-observable-screen-model.md) | 화면 상태는 화면마다 @Observable 화면 모델 | 채택 |
| [0030](0030-ios-openapi-client.md) | API 클라이언트는 OpenAPI에서 swift-openapi-generator로 만든다 | 채택 |
| [0031](0031-ios-ci-self-hosted.md) | iOS CI는 개발 Mac 셀프 호스티드 러너, ios 작업 폴더도 자동 머지 | 채택 |
| [0032](0032-ocr-on-device.md) | OCR은 기기에서 하고, 워커는 기기 OCR 결과로 분석한다 | 채택 |
| [0033](0033-hosting-macbook-then-lightsail.md) | 처음에는 집 맥북 한 대에서 운영하고, 조건이 차면 Lightsail 서울로 옮긴다 | 채택 |
| [0034](0034-embedding-voyage-4-lite.md) | 문장 임베딩 모델을 Voyage `voyage-4-lite`(1024차원)로 바꾼다 | 채택 |
| [0035](0035-ops-remote-access-tailscale.md) | 운영 맥북 원격 접속은 Tailscale SSH(오픈소스 tailscaled)로 한다 | 채택 |
| [0036](0036-ops-db-access-loopback-tunnel.md) | 운영 DB 조회는 루프백 포트 + Tailscale SSH 터널 + 읽기 전용 역할 | 채택 |
| [0037](0037-ios-data-change-events.md) | 화면 사이 데이터는 앱 전체 알림으로 맞추고, 출시 뒤 공유 저장소로 옮긴다 | 채택 |

0015~0017, 0023, 0024는 작업 흐름에 관한 결정이었고 2026-11-03에 지웠습니다. 번호는 다시 쓰지 않습니다. 0019~0022는 iOS 결정 PR(#21)이 쓰려던 번호인데 그 PR은 머지하지 않고 닫았습니다. 번호는 다시 쓰지 않으므로 iOS 결정은 0027부터 썼습니다.

## 결정 목록 D01~D21 (2026-10-30)

자율 구현 전에 문서의 빈 곳을 한 번에 정한 기록입니다. 문서에서 "결정 D07"처럼 가리킵니다. 대안을 비교한 설계 결정은 ADR로, 나머지는 해당 문서에 바로 반영했습니다. 아래 "반영한 곳"의 `work/...`는 `../../work/`, `common/...`은 `../../common/` 아래에 있습니다.

| 번호 | 결정 | 반영한 곳 |
| --- | --- | --- |
| D01 | 애플 `authorizationCode`는 로그인 때 교환해 리프레시 토큰을 암호화 저장, 계정 삭제 때 해지 | `work/2026-10-30-auth/spec.md`, `work/2026-11-04-user-settings/spec.md`, ERD |
| D02 | 계정 삭제 요청 때 공급자 연결과 이메일을 바로 지움. 같은 공급자로 다시 로그인하면 새 계정 | `work/2026-11-04-user-settings/spec.md` SET-05 |
| D03 | "알림 물어봤음"은 `PATCH /me/settings`의 `notificationAsked` | `work/2026-11-04-user-settings/spec.md`, `common/conventions.md` |
| D04 | `reviewEnabled` 처음 값은 `false` | `work/2026-11-04-user-settings/spec.md`, ERD |
| D05 | 서재 읽는 책의 "지난번 N쪽"(`lastPage`)을 뺌 | `work/2026-11-04-book-library/spec.md` "책 한 권의 모양", 시안 S03 |
| D06 | 이어서 하기의 "N장 남음"은 `remainingPhotoCount`(임시 저장이 없는 사진 수) | `work/2026-11-04-book-library/spec.md` "다른 기능이 채울 칸" |
| D07 | 멱등성 장부 | [0010](0010-idempotency.md) |
| D08 | 작업 큐 임대 방식과 재시도 간격 | [0011](0011-job-queue-lease.md) |
| D09 | 워커는 결과를 DB에 직접 씀 | [0012](0012-worker-writes-db.md) |
| D10 | 표시 문장은 `page_sentences.mark_type`·`mark_group`, `highlights`는 확정 때만 | `work/2026-11-05-review-look-back/spec.md`, ERD |
| D11 | 썸네일은 앱이 만듦(서버 없음). 임베딩은 작업 종류로 같은 큐 | `work/2026-11-05-photo-capture/spec.md`, `work/2026-11-05-highlight-my-sentences/spec.md`, `ios/CLAUDE.md`, ERD |
| D12 | 다시 찍은 사진은 바로 그 자리에 보이고, 교체된 사진은 50장에 세지 않음. 이전 사진은 `replaced`로 남기고 결과만 지움 | `work/2026-11-05-photo-capture/spec.md`, P-CAP-04 |
| D13 | 되짚어 보기 완료 트랜잭션 | [0013](0013-review-complete-transaction.md) |
| D14 | 해보기 제안 동시성 | [0014](0014-action-suggestion-concurrency.md) |
| D15 | 제안과 해보기는 ID 하나(`ac_`) | `work/2026-11-05-action-suggest/spec.md` |
| D16 | 제안 실패 뒤 다시 받는 길은 없음. 다시 제안이 실패하면 횟수를 깎지 않음 | `work/2026-11-05-action-suggest/spec.md` |
| D17 | 문장 삭제는 소프트 삭제 | `work/2026-11-05-highlight-my-sentences/spec.md`, ERD |
| D18 | 복습 푸시에 `highlightId` | `work/2026-11-06-reminder-daily-review/spec.md` |
| D19 | `/similar` 응답에 `bookId`·`page` | `work/2026-11-05-highlight-my-sentences/spec.md` |
| D20 | "다른 문장 보기 N"은 카드에 보이는 문장을 뺀 수(`otherSentenceCount`) | `work/2026-11-05-review-look-back/spec.md`, REV-14, 시안 S08 |
| D21 | 임베딩 모델은 개인화 단계에서 정함 | [0025](0025-embedding-voyage.md)(2026-11-05 정함), [0034](0034-embedding-voyage-4-lite.md)(2026-11-15 모델 바꿈) |

