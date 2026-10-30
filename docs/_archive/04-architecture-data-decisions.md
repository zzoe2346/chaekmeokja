# 책 하이라이트 문장화 서비스: 백엔드 중심 계획

Oct 23, 2026 · @SeongHun

백엔드 직무 어필이 목표라면 iOS는 최소한으로 줄이고, 비동기 파이프라인·LLM 연동·품질 관리 같은 서버 설계 깊이에 시간을 쓰는 편이 유리합니다. 전체 5\~7주를 잡고, 3\~4단계까지 끝나면 이력서에 쓸 수 있는 상태가 됩니다.

## 방향 조정

> 이 섹션과 "사용자 플로우"는 2026-10-23 초기 구상이다. 이후 기획에서 iOS는 촬영·되짚어 보기·해보기·복습까지 포함하는 앱으로 구체화됐고(`01-screens.md`, `02-functional-spec-and-policies.md`), "결과 확인"은 "되짚어 보기"로 바뀌었다. 세부 동작은 기능 명세를 따른다. 백엔드에 무게를 두는 방향은 그대로다.

서버 설계 이야기가 가장 많이 나오는 구조로 바꿉니다. 기술을 위한 기술이 되지 않도록, "왜 이렇게 나눴는가"에 답할 수 있을 때만 도입합니다.

- **iOS는 "업로드 클라이언트" 수준으로**: 촬영, 업로드, 결과 목록 조회까지만 만듭니다. 시작은 웹 업로드 페이지나 SwiftUI 화면 하나로 하고, 서버가 안정된 뒤에 앱을 붙입니다. Swift 학습에 쓰는 시간을 줄이는 것이 목적입니다.
- **OCR은 기기 내장보다 서버 파이프라인으로**: 이미지 업로드 후 비동기로 OCR과 LLM 정제를 거치는 구조가 백엔드 포트폴리오에서 이야기할 거리가 훨씬 많습니다. 기기 내 처리와 서버 처리의 개인정보·비용 트레이드오프는 ADR에 비교해 남깁니다.
- **형광펜 구간 추출은 Python 워커(OpenCV 등)로 분리**: Spring 서버는 작업 큐에 넣고 결과를 받는 역할을 하며, 서비스 간 통신, 실패 처리, 재시도를 자연스럽게 다루게 됩니다. 과하다 싶으면 모놀리스로 시작하고 나중에 분리해도 됩니다.

## 사용자 플로우

핵심 가치는 "찍고 바로 책으로 돌아간다, 정리는 서버가 해 둔다"입니다. 독서 중에는 문장을 고르지 않으니 몰입이 깨지지 않고, "독서 세션"이 비동기 작업을 묶는 단위가 됩니다.

1. **독서 시작**: 책을 고르고 세션을 시작합니다. 타이머는 부가 기능입니다.
2. **촬영**: 좋은 페이지가 나오면 찍기만 합니다. 형광펜, 밑줄, 괄호, 표시 없음 모두 가능합니다.
3. **백그라운드 처리**: 찍는 순간 업로드하고 큐에 넣어 바로 처리를 시작합니다. 오프라인이면 기기에 보관했다가 나중에 올립니다.
4. **독서 끝**: 처리 시작 버튼이 아니라 세션을 마감하고 결과를 모으는 이벤트입니다. 남은 작업이 있으면 완료된 것부터 보여주고, 다 끝나면 푸시 알림을 보냅니다.
5. **결과 확인**: 표시한 문장과 추천 문장을 보여주고, 사용자가 확정·수정·삭제합니다.
   - 표시 없는 사진은 LLM이 페이지에서 핵심 문장 후보를 골라 "이 문장이었나요?"라고 제안합니다.
   - 표시가 있는 페이지도 같은 페이지에서 함께 기억할 문장을 1\~2개 추천합니다.
   - 사용자의 수정과 추천 채택 여부는 정확도·추천 품질을 측정하는 정답 데이터가 됩니다.

예외 처리: 끝을 누르지 않고 앱을 닫으면 일정 시간 활동이 없을 때 세션을 자동 마감합니다. 세션 상태는 진행 중 → 마감 → 처리 완료의 상태 머신으로 관리합니다.

## 아키텍처와 데이터 흐름

&#91;embedded content: 서버 아키텍처와 데이터 흐름 · 7개 구성요소\]

Spring 서버는 원본을 저장하고 작업을 큐에 넣은 뒤 바로 응답합니다. 오래 걸리는 판별과 LLM 처리는 워커가 맡고, 재시도·실패 처리·멱등성은 큐와 워커 사이에서 다룹니다.

## 데이터 모델

사진은 독서 세션에 속하고, 처리 작업과 추출 문장은 사진에 매달립니다.

```mermaid
erDiagram
  USERS ||--o{ AUTH_PROVIDERS : signs_in_with
  USERS ||--o{ REFRESH_TOKENS : holds
  USERS ||--o{ DEVICES : notifies
  USERS ||--o{ BOOKS : owns
  BOOKS ||--o{ READING_SESSIONS : has
  READING_SESSIONS ||--o{ PAGE_IMAGES : contains
  PAGE_IMAGES ||--o{ PROCESSING_JOBS : triggers
  PAGE_IMAGES ||--o{ PAGE_SENTENCES : splits_into
  PAGE_IMAGES ||--o| REVIEW_DRAFTS : draft_of
  PAGE_IMAGES ||--o{ HIGHLIGHTS : yields
  HIGHLIGHTS ||--o{ HIGHLIGHT_TAGS : tagged
  TAGS ||--o{ HIGHLIGHT_TAGS : labels
  READING_SESSIONS ||--o{ ACTION_ITEMS : suggests
  ACTION_ITEMS ||--o{ ACTION_SOURCES : cites
  HIGHLIGHTS ||--o{ ACTION_SOURCES : source_of
  USERS ||--o{ REVIEWS : gets
  HIGHLIGHTS ||--o{ REVIEWS : reviewed_as
  USERS ||--o{ EVENTS : logs
  USERS {
    bigint id PK
    string email
    time review_notify_at
    string time_zone
    boolean review_enabled
    boolean hide_preview
    timestamp deleted_at
  }
  AUTH_PROVIDERS {
    bigint id PK
    bigint user_id FK
    string provider
    string provider_user_id
    string apple_auth_code
  }
  REFRESH_TOKENS {
    bigint id PK
    bigint user_id FK
    string token_hash
    timestamp expires_at
    timestamp revoked_at
  }
  DEVICES {
    string id PK
    bigint user_id FK
    string push_token
    string app_version
  }
  BOOKS {
    bigint id PK
    bigint user_id FK
    string title
    string author
    string status
  }
  READING_SESSIONS {
    bigint id PK
    bigint book_id FK
    string status
    timestamp started_at
    timestamp last_activity_at
    timestamp ended_at
    int regenerations_used
  }
  PAGE_IMAGES {
    bigint id PK
    bigint session_id FK
    string storage_key
    int shot_order
    int page_number
    string status
    float ocr_confidence
    float blur_score
    jsonb client_ocr
    bigint replaced_by FK
  }
  PROCESSING_JOBS {
    bigint id PK
    bigint image_id FK
    string status
    int retry_count
    timestamp run_after
  }
  PAGE_SENTENCES {
    bigint id PK
    bigint image_id FK
    int idx
    text raw_text
    string bbox
  }
  REVIEW_DRAFTS {
    bigint image_id PK
    jsonb selections
    jsonb manual_texts
    boolean skipped
    timestamp updated_at
  }
  HIGHLIGHTS {
    bigint id PK
    bigint image_id FK
    int sentence_start_idx
    int sentence_end_idx
    int sentence_count
    text text
    text corrected_text
    string mark_type
    string detected_by
    string review_status
    vector embedding
  }
  TAGS {
    bigint id PK
    bigint user_id FK
    string name
  }
  HIGHLIGHT_TAGS {
    bigint highlight_id FK
    bigint tag_id FK
  }
  ACTION_ITEMS {
    bigint id PK
    bigint session_id FK
    string status
    text content
    text original_content
    timestamp done_at
    timestamp deleted_at
  }
  ACTION_SOURCES {
    bigint action_id FK
    bigint highlight_id FK
  }
  REVIEWS {
    bigint id PK
    bigint user_id FK
    bigint highlight_id FK
    date review_date
    timestamp push_sent_at
    string answer
  }
  EVENTS {
    uuid event_id PK
    bigint user_id FK
    string name
    jsonb props
    timestamp occurred_at
  }
  IDEMPOTENCY_KEYS {
    string key PK
    bigint user_id FK
    string request_hash
    jsonb response
    timestamp expires_at
  }
```

- `PROCESSING_JOBS`를 분리해 두면 재처리 이력과 실패·재시도 횟수를 추적할 수 있고, `idempotency_key`(지금은 별도 IDEMPOTENCY\_KEYS 테이블)로 같은 업로드의 중복 작업을 막습니다.
- **문장 단위 + 합치기**: OCR 결과를 `PAGE_SENTENCES`에 페이지 내 순서(`idx`)대로 저장하고, 저장한 문장(묶음)인 `HIGHLIGHTS`는 그 목록의 `sentence_start_idx`\~`sentence_end_idx`만 가집니다. 합치기는 끝 번호를 늘리는 것, 나누기는 한 행을 두 행으로 쪼개는 것이라 로직이 단순하고, 같은 사진 안 이어진 문장만 합칠 수 있다는 규칙도 `image_id`와 번호 연속성으로 검증할 수 있습니다.
- 자동 판별이든 직접 고르기든 저장 형태는 같고, 어떻게 골랐는지는 `detected_by`(OpenCV·LLM·사용자)로만 구분합니다.
- `text`(원문 묶음)와 `corrected_text`(LLM 교정)를 둘 다 남겨 교정 전후를 비교하고, LLM이 지어낸 문장인지 `PAGE_SENTENCES` 원문과 대조합니다.
- `review_status`(제안·확정·해제)로 미리 선택된 문장의 해제 비율과 추천 문장 채택 비율을 계산합니다. 되짚어 보기 A안을 검증하는 데이터입니다.
- `ACTION_ITEMS`는 출처 묶음과 세션을 함께 가지고, `regenerate_count`로 다시 제안받기 횟수 제한과 LLM 호출 비용을 추적합니다.
- `PAGE_IMAGES.ocr_confidence`가 낮으면 되짚어 보기에서 "글자를 잘 읽지 못했어요" 표시를 붙입니다.

* **글자를 못 읽은 사진**: 사용자가 직접 입력한 문장은 `PAGE_SENTENCES`와 연결되지 않으므로 `HIGHLIGHTS.sentence_start_idx`·`sentence_end_idx`를 비워 두고 `text`만 저장하며, `detected_by = 사용자`, `mark_type = 직접 입력`으로 구분합니다. 다시 찍기는 되짚어 보기 안에서 바로 같은 `shot_order` 자리를 교체하고, "나중에 다시 찍기"(대기 상태)는 MVP에서 뺀니다. `ocr_confidence` 분포, 직접 입력·건너뛰기 비율로 이 경로가 얼마나 쓰이는지 확인합니다.
* **API 명세에 맞춰 추가(2026-10-24)**: 계정·인증(`AUTH_PROVIDERS`, `REFRESH_TOKENS`, `DEVICES`), 되짚어 보기 임시 선택(`REVIEW_DRAFTS`), 복습(`REVIEWS`), 수집·멱등(`EVENTS`, `IDEMPOTENCY_KEYS`). 해보기는 제안과 저장을 같은 `ACTION_ITEMS`에 `status`(proposed·todo·done·dismissed·replaced)로 두고, 다시 제안 횟수는 세션 단위(`READING_SESSIONS.regenerations_used`)로 옮겼다. 근거 문장이 여러 개일 수 있어 해보기↔문장은 연결 테이블(`ACTION_SOURCES`)로 둔다. 멱등성 키는 사진별 칼럼 대신 `IDEMPOTENCY_KEYS`로 모았다.

## 주요 설계 결정

각 결정은 ADR로 남기고, 측정 결과가 나오면 다시 검토합니다.

| 결정 | 선택 | 근거 | 대가·재검토 조건 |
| --- | --- | --- | --- |
| OCR 위치 | 서버 | 형광펜·밑줄 판별과 한 곳에서 처리, 앱 업데이트 없이 알고리즘 개선, 원본 재처리, OCR 엔진 비교 가능 | 저장 비용, 사진 개인정보, 업로드 대기. 원본 보관 기간 정책 필요. 기기 내 미리보기 하이브리드는 이후 검토 |
| 표시 판별 | 규칙 기반(OpenCV) 우선, 애매한 경우만 멀티모달 LLM | OpenCV는 싸고 빠르고 결과가 일정함. LLM은 괄호·연필 등 다양한 표시에 유연 | LLM은 비용·지연·환각. LLM이 고른 문장이 OCR 원문에 있는지 서버에서 검증 |
| 1차 지원 범위 | 형광펜 + 진한 펜 밑줄 | 모든 표시를 다루면 검증에 몇 주 소요 | 실패하거나 지원하지 않는 표시는 전체 OCR 후 사용자가 직접 선택 |
| 작업 큐 | PostgreSQL DB 큐(`FOR UPDATE SKIP LOCKED`) | 추가 인프라 없음, 사진 저장과 작업 등록을 한 트랜잭션으로 묶음, 병목은 큐가 아니라 워커 | `JobQueue` 인터페이스로 감싸 두고, 부하 테스트에서 한계가 보이면 Redis Streams + 트랜잭셔널 아웃박스로 교체 |
| 처리 시점 | 촬영 즉시 | 독서 끝에 몰아서 처리하면 사용자가 기다림 | 오프라인 업로드 재시도, 세션 완료 판단 로직 필요 |
| 데이터베이스 | PostgreSQL + pgvector (MySQL이 더 익숙하지만 선택) | 비슷한 문장(MY-04)을 문장 데이터와 같은 DB·트랜잭션에서 SQL로 찾을 수 있음. "세션당 진행 중 제안 최대 3개" 같은 조건부 제약을 부분 인덱스로 보장. MySQL 커뮤니티판은 9.x 기준 VECTOR 타입은 있지만 DISTANCE()가 HeatWave on OCI·MySQL AI 전용이고 벡터 인덱스도 없음(2026-10 확인, MySQL 9.5 매뉴얼). 개인 프로젝트에서 익숙한 스택 밖의 DB를 익히려는 목적도 있음. SKIP LOCKED·JSON은 둘 다 되므로 이유에서 뛸 | 학습 비용(MVCC·VACUUM, 잠금 차이, 문법). 유사도 검색은 사용자별 수천 건 이하라 벡터 인덱스 없이 정확 계산으로 충분. 대안은 MySQL에 임베딩을 저장하고 애플리케이션에서 계산. 문장이 사용자당 수만 건을 넘거나 전체 검색이 필요해지면 HNSW 인덱스나 별도 벡터 저장소를 검토 |

## 백엔드 관점에서 보여줄 수 있는 주제

다섯 가지 영역에서 설계 판단과 그 근거를 남길 수 있습니다.

| 영역 | 보여줄 내용 |
| --- | --- |
| 비동기 처리 파이프라인 | 업로드 → 객체 스토리지 → 큐 → 워커 → DB, 작업 상태 관리, 재시도, 멱등성, 실패 시 보상 처리 |
| LLM 연동 설계 | 공급자 추상화 계층, 타임아웃·재시도·폴백, 호출 비용 추적, 결과 캐싱, 사용자별 호출 제한 |
| 데이터 모델링 | 책·페이지·하이라이트·태그 관계, 임베딩 저장과 유사도 검색(PostgreSQL + pgvector) |
| 품질 관리 | 테스트셋 기반 정확도 측정, 프롬프트 버전 관리, 모델별 비용·지연시간 비교 |
| 운영 | Docker, CI/CD, 로그·메트릭 모니터링, 간단한 부하 테스트 결과 |

처음부터 Kafka나 Kubernetes를 넣을 필요는 없습니다. DB 기반 작업 큐나 Redis로 시작해 병목이 실제로 생겼을 때 교체하고, 그 과정을 기록하는 쪽이 더 설득력 있습니다.

## 수정된 순서

8단계로 진행하며 전체 5\~7주를 목표로 합니다. 3\~4번까지 끝나면 이력서에 쓸 수 있으니, 그 시점에 프로젝트를 공개하고 지원과 병행합니다.

1. **핵심 검증 (3\~5일)**: 책 사진 20\~30장으로 형광펜·밑줄 구간 추출이 되는지 스크립트로 실험합니다. 가장 큰 불확실성이라 제일 먼저 합니다.
2. **설계 문서 (2\~3일)**: 요구사항, ERD, 아키텍처 그림, API 명세를 작성합니다. 이것도 포트폴리오 산출물입니다.
3. **백엔드 핵심 (1.5\~2주)**: 인증, 업로드 API, 비동기 처리 파이프라인, DB, 테스트 코드를 만듭니다.
4. **LLM 레이어 (1주)**: OCR 오타 교정, 문장 정리, 태깅을 붙이고 평가셋과 비교 기록을 시작합니다.
5. **개인화 (1주)**: 임베딩 기반 유사 문장 추천과 복습 문장 선정 로직을 넣습니다.
6. **배포·운영 (3\~5일)**: Docker, CI/CD, 모니터링, 부하 테스트를 갖춥니다.
7. **최소한의 iOS 클라이언트 (1주)**: 촬영·업로드·조회만 구현합니다.
8. **마케팅 자동화는 가장 작게**: 주간 하이라이트를 카드로 만들어 SNS 게시글 초안을 생성하는 스케줄러 정도면 충분합니다. 게시는 직접 승인하는 구조가 안전합니다.

## Claude 활용 방법 (백엔드 중심)

구현은 맡기되, 직접 설명할 수 있는 코드만 남기는 것이 원칙입니다.

- **설계 리뷰어**: ERD, 아키텍처, 장애 시나리오를 반박하듯 점검받습니다. 면접 예행연습이 됩니다.
- **Claude Code로 구현**: 보일러플레이트, 테스트 코드, Dockerfile, CI 설정을 맡기고, 핵심 로직은 직접 짜서 리뷰를 받습니다. 직접 설명할 수 없는 코드는 면접에서 약점이 됩니다.
- **평가셋·프롬프트 개선**: 테스트 케이스와 평가 기준을 함께 설계하고, 결과를 분석해 프롬프트 개선 이력을 남깁니다.
- **문서화**: ADR, README, 개발 블로그 글, 이력서의 프로젝트 항목까지 정리합니다.

## 1차 검증 결과: 형광펜·밑줄 검출

2026년 10월 23일, 실제 책 사진 6장(형광펜 5장, 볼펜 밑줄 1장)으로 OpenCV 규칙 기반 검출을 두 번 돌렸습니다. 형광펜은 규칙 기반으로 6장 모두 영역을 찾았고, 밑줄은 오검출이 남아 LLM 보조가 필요합니다.

| 사진 | 표시 | 실제 표시 줄 | 1차 검출 | 2차 검출 |
| --- | --- | --- | --- | --- |
| 0566 | 형광펜 | 4줄 | 4줄 정확 | 4줄 모두 덮음(이웃 줄 합쳐짐) |
| 0567 | 형광펜, 페이지 기울어짐 | 5줄 | 0줄 | 5줄 모두 덮음 |
| 0568 | 형광펜 | 6줄 | 3줄 | 6줄 모두 덮음 |
| 0570 | 형광펜 | 2줄 | 2줄 정확 | 2줄 정확 |
| 0571 | 볼펜 밑줄(손으로 그음) | 4줄 | 일부 조각 | 4줄을 7조각으로 덮음 |
| 0572 | 형광펜 | 2줄 | 2줄 정확 | 2줄 정확 |

**방법**: 형광펜은 HSV 색 범위(색상 22\~58, 채도 42 이상)로 마스크를 만들고, 가로로 이어 붙인 띠를 기울기까지 고려한 회전 사각형으로 길이·두께·비율을 걸러 찾았습니다. 밑줄은 어두운 잉크를 이진화한 뒤 긴 가로 커널로 열림 연산해 긴 가로선만 남기고, 선 위에 글자가 있는지로 걸렀습니다. 1차에서 2차로 가며 기울기 대응, 채도 기준 완화, 손으로 그은 선 대응, 사진 가장자리 제외를 추가했습니다.

**알게 된 것**

1. 형광펜 부분의 채도는 60 이상, 종이는 6 안팎이라 색으로 깔끔하게 갈린다. 기울기만 처리하면 규칙 기반으로 충분하다.
2. 형광펜은 줄 중간에서 시작·끝나거나 여러 문장에 걸쳐 이어 칠한 경우가 많다. "칠해진 영역 → 문장" 변환 단계가 필요하고, "최소 단위는 문장, 이어진 문장은 자동 묶음" 결정이 실제 데이터와 맞는다.
3. 밑줄은 굵은 글자 획을 밑줄로 착각하는 오검출이 남는다. 애매한 경우 멀티모달 LLM으로 넘기는 구조가 필요하다.
4. 기울어짐, 휜 페이지, 손가락, 그림자, 사진에 함께 찍힌 형광펜이 변수였다. 촬영 단계의 페이지 보정(문서 스캐너 방식)이 뒤 단계를 크게 쉽게 만든다.

**한계**: 실험 환경에 한국어 OCR 엔진이 없어, 영역을 문장 텍스트로 바꾸는 단계는 잘라 낸 이미지를 사람이 읽어 확인했다. 실제 OCR 정확도는 개발 단계에서 비교한다. HEIC 원본은 실험 환경에서 직접 디코딩해 1800px JPEG로 변환해 썼다.

## 다음 단계

1차 검증으로 형광펜 자동 판별이 가능하다는 걸 확인했습니다. 남은 기획(화면 시안, 기능 명세·정책서, 성공 지표)을 마치면 API 명세로 개발을 시작하고, 아래 개발 단계 항목은 그때 진행합니다.

- [x] 형광펜·밑줄 사진 확보
- [x] 사용자 플로우, 아키텍처, ERD 초안
- [x] 컨셉, 화면 목록, 디자인 시스템
- [x] 사진 6장으로 형광펜·밑줄 1차 검증
- [x] 기획 마무리: 화면 시안, 기능 명세·정책서, 성공 지표
- [ ] (개발 단계) 칠해진 영역을 문장으로 바꾸는 규칙 정하기
- [ ] (개발 단계) 한국어 OCR 후보 비교: Apple Vision, CLOVA OCR 등을 같은 사진으로. 앱이 기기 OCR 결과(clientOcr)를 함께 보내는 하이브리드 실험 포함(API 명세 열린 질문)
- [ ] (개발 단계) 밑줄의 LLM 보조 판별 실험과 비용·정확도 비교
