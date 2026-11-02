# 설계 결정 기록 (ADR)

대안을 비교해 고른 설계 결정을 한 파일에 하나씩 남깁니다. 면접에서 "왜 이렇게 했나"에 답하는 기록입니다.

- 기획 결정(동작, 정책 숫자)은 여기 쓰지 않고 `product/features/`의 완료 기준과 정책 표를 바로 고칩니다.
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
| [0001](0001-ocr-on-server.md) | OCR은 서버에서 한다 | 채택 |
| [0002](0002-mark-detection-rule-first.md) | 표시 판별은 규칙 기반(OpenCV) 우선, 애매하면 멀티모달 LLM | 채택 |
| [0003](0003-mvp-mark-scope.md) | 1차 지원 표시는 형광펜과 진한 펜 밑줄 | 채택 |
| [0004](0004-db-job-queue.md) | 작업 큐는 PostgreSQL DB 큐 | 채택 |
| [0005](0005-process-on-capture.md) | 분석은 촬영 즉시 시작 | 채택 |
| [0006](0006-postgresql-pgvector.md) | 데이터베이스는 PostgreSQL + pgvector | 채택 |
| [0007](0007-recommend-without-marks.md) | 핵심 문장 추천은 표시 정보 없이 고르게 한다 | 채택 |
| [0008](0008-module-boundary-check.md) | 모듈 경계는 Spring Modulith와 ArchUnit 테스트로 검사한다 | 채택 |
| [0009](0009-spring-boot-4.md) | Spring Boot 4.1로 시작한다 | 채택 |
| [0010](0010-idempotency.md) | 멱등성은 (사용자, 엔드포인트, 꼬리표) 장부로, 사진 등록만 자원 재사용 | 채택 |
| [0011](0011-job-queue-lease.md) | 작업 큐는 임대 방식, 재시도 30초·2분·10분 | 잠정 |
| [0012](0012-worker-writes-db.md) | 워커는 결과를 DB에 직접 쓴다 | 잠정 |
| [0013](0013-review-complete-transaction.md) | 되짚어 보기 완료는 한 트랜잭션, 후속은 기록되는 이벤트 | 잠정 |
| [0014](0014-action-suggestion-concurrency.md) | 해보기 제안은 "생성 중" 선점 + 자리 번호 유일 인덱스 | 잠정 |
| [0015](0015-human-merge-first.md) | 모든 PR은 사람이 머지하고, 자동 머지는 근거가 쌓이면 연다 | 채택 |
| [0016](0016-review-depth-rules.md) | 리뷰 깊이는 경로 규칙 파일로 CI가 계산한다 | 채택 |
| [0017](0017-acceptance-test-review-split.md) | 인수 테스트 검토는 사람이 의도를, 기계와 독립 AI가 번역을 본다 | 채택 |
| [0018](0018-local-s3-seaweedfs.md) | 로컬 S3 호환 저장소는 SeaweedFS로 한다 | 채택 |
| [0019](0019-ios-26-minimum.md) | iOS 앱은 iOS 26 이상만 지원한다 | 채택 |
| [0020](0020-ios-observable-state.md) | iOS 화면 상태는 `@Observable` 화면 모델로, 구조 라이브러리 없이 | 채택 |
| [0021](0021-ios-xcode-project-packages.md) | iOS는 Xcode 기본 프로젝트 + 로컬 Swift 패키지 2개 | 채택 |
| [0022](0022-ios-handwritten-api-client.md) | iOS API 클라이언트는 손으로 쓴다 | 채택 |

## 결정 목록 D01~D21 (2026-10-30)

자율 구현 전에 문서의 빈 곳을 한 번에 정한 기록입니다. 문서에서 "결정 D07"처럼 가리킵니다. 대안을 비교한 설계 결정은 ADR로, 나머지는 해당 문서에 바로 반영했습니다.

| 번호 | 결정 | 반영한 곳 |
| --- | --- | --- |
| D01 | 애플 `authorizationCode`는 로그인 때 교환해 리프레시 토큰을 암호화 저장, 계정 삭제 때 해지 | `api/auth.md`, `api/settings.md`, ERD |
| D02 | 계정 삭제 요청 때 공급자 연결과 이메일을 바로 지움. 같은 공급자로 다시 로그인하면 새 계정 | `api/settings.md`, `features/settings.md` SET-05 |
| D03 | "알림 물어봤음"은 `PATCH /me/settings`의 `notificationAsked` | `api/settings.md`, `api/conventions.md` |
| D04 | `reviewEnabled` 처음 값은 `false` | `api/settings.md`, ERD |
| D05 | 서재 읽는 책의 "지난번 N쪽"(`lastPage`)을 뺌 | `api/library.md`, 시안 S03 |
| D06 | 이어서 하기의 "N장 남음"은 `remainingPhotoCount`(임시 저장이 없는 사진 수) | `api/library.md` |
| D07 | 멱등성 장부 | [0010](0010-idempotency.md) |
| D08 | 작업 큐 임대 방식과 재시도 간격 | [0011](0011-job-queue-lease.md) (잠정) |
| D09 | 워커는 결과를 DB에 직접 씀 | [0012](0012-worker-writes-db.md) (잠정) |
| D10 | 표시 문장은 `page_sentences.mark_type`·`mark_group`, `highlights`는 확정 때만 | `api/review.md`, ERD |
| D11 | 썸네일은 앱이 만듦(서버 없음). 임베딩은 작업 종류로 같은 큐 | `api/review.md`, `ios/CLAUDE.md`, ERD |
| D12 | 다시 찍은 사진은 바로 그 자리에 보이고, 교체된 사진은 50장에 세지 않음. 이전 사진은 `replaced`로 남기고 결과만 지움 | `api/session-capture.md`, P-CAP-04 |
| D13 | 되짚어 보기 완료 트랜잭션 | [0013](0013-review-complete-transaction.md) (잠정) |
| D14 | 해보기 제안 동시성 | [0014](0014-action-suggestion-concurrency.md) (잠정) |
| D15 | 제안과 해보기는 ID 하나(`ac_`) | `api/action.md` |
| D16 | 제안 실패 뒤 다시 받는 길은 없음. 다시 제안이 실패하면 횟수를 깎지 않음 | `api/action.md` |
| D17 | 문장 삭제는 소프트 삭제 | `api/highlights.md`, ERD |
| D18 | 복습 푸시에 `highlightId` | `api/reminder.md` |
| D19 | `/similar` 응답에 `bookId`·`page` | `api/highlights.md` |
| D20 | "다른 문장 보기 N"은 카드에 보이는 문장을 뺀 수(`otherSentenceCount`) | `api/review.md`, REV-14, 시안 S08 |
| D21 | 임베딩 모델은 개인화 단계에서 정함 | `open-questions.md` |

## 결정 목록 D22~D35 (2026-11-02, iOS)

iOS 개발 계획([`../ios-plan.md`](../ios-plan.md))을 시작하며 정한 기록입니다.

| 번호 | 결정 | 반영한 곳 |
| --- | --- | --- |
| D22 | iOS 1차 범위는 핵심 루프(S03, S05, S06, S08, S10, S11)와 S04 책 추가. S01 로그인, S19 업데이트 필요를 포함한 MVP의 나머지 화면은 그 뒤에 하나씩 | `roadmap.md` 7, `ios-plan.md` |
| D23 | 디자인 시스템과 앱 뼈대(I1, I2)는 지금부터 백엔드와 병행. 서버 연결(I3부터)은 해당 API가 생긴 뒤 | `roadmap.md` 7, `ios-plan.md` |
| D24 | 최소 iOS 26 | [0019](0019-ios-26-minimum.md) |
| D25 | 로그인은 애플을 먼저. 카카오·구글·네이버는 D22 범위 뒤. 개발용 로그인은 두지 않는다(D33) | `ios-plan.md` |
| D26 | 화면 상태는 `@Observable` 화면 모델, 구조 라이브러리 없음 | [0020](0020-ios-observable-state.md) |
| D27 | Xcode 기본 프로젝트 + 로컬 패키지 `DesignSystem`, `APIClient` | [0021](0021-ios-xcode-project-packages.md) |
| D28 | 개발자 계정은 무료로 시작. 애플 로그인, 푸시, TestFlight가 필요해질 때 유료 | `ios-plan.md` |
| D29 | 1차에도 탭 3개(서재, 문장, 해보기)를 둔다. 범위 밖 탭과 서재에서 범위 밖 화면(문장 상세, 책 상세, 복습 카드)으로 가는 길은 "준비 중" 빈 화면 | `ios-plan.md` |
| D30 | 처음 알림 묻기(ACT-06)는 1차에서 뺀다. 푸시와 복습 카드를 만들 때 함께 | `ios-plan.md` |
| D31 | iOS 업로드 큐(오프라인 보관, 재시도, 이어 올리기)를 사람이 설계하는 영역에 더한다 | 루트 `CLAUDE.md`, `git.md`, `ios/CLAUDE.md` |
| D32 | iOS PR은 사람이 머지한다. 모든 PR을 사람이 머지하기로 해서([0015](0015-human-merge-first.md)) iOS만의 규칙은 따로 두지 않는다 | [0015](0015-human-merge-first.md) |
| D33 | 1차에는 로그인 화면(S01) 대신 애플 로그인 버튼 하나만 임시로 둔다. 개발용 로그인은 만들지 않는다(API 계약 그대로). 나이 확인·약관 화면(AUTH-04)도 1차 밖이라, 다른 사람이 쓰기 전(TestFlight 전)에 S01과 함께 만든다 | `ios-plan.md` |
| D34 | API 클라이언트는 `URLSession`과 `Codable`로 손으로 쓰고, 문서의 JSON 예시를 디코딩하는 테스트로 어긋남을 본다 | [0022](0022-ios-handwritten-api-client.md) |
| D35 | 포맷은 swift-format(Xcode 툴체인에 들어 있는 `swift format`). SwiftLint·SwiftFormat은 쓰지 않는다 | `ios/CLAUDE.md` |
