# 아키텍처

- 데이터 모델: 서버 Flyway 마이그레이션 · API 공통 규칙: [`server/CLAUDE.md`](../../server/CLAUDE.md) "API 규칙" · 설계 결정: [`decisions/`](../dev/decisions/README.md)

## 구성

```mermaid
flowchart LR
  App["iOS 앱<br/>SwiftUI"] -->|"REST + JWT"| API["Spring Boot API"]
  App -->|"presigned PUT"| S3[("객체 저장소<br/>S3 호환")]
  API -->|"사진 + 작업 등록<br/>한 트랜잭션"| PG[("PostgreSQL + pgvector<br/>데이터 · 작업 큐 · 임베딩")]
  Worker["Python 워커<br/>OpenCV · LLM"] -->|"FOR UPDATE SKIP LOCKED"| PG
  Worker -->|"원본 읽기"| S3
  Worker -->|"핵심 문장 추천"| LLM["Claude API"]
  Worker -->|"문장 임베딩"| EMB["임베딩 API"]
  API -->|"해보기 제안, AI 교정(누를 때만)"| LLM
  API -->|"복습 푸시"| APNs["APNs"]
  APNs -.-> App
```

- 서버는 짧은 요청만 처리하고 오래 걸리는 분석은 DB 작업 큐를 통해 워커로 넘긴다. 서버와 워커는 큐(PostgreSQL)로만 통신한다.
- 움직이는 그림과 단계별 흐름: [백엔드 아키텍처](https://claude.ai/artifact/Mp2Q5ZPs2xFQ3WgUBJykEH)

Spring 서버는 원본을 저장하고 작업을 큐에 넣은 뒤 바로 응답합니다. 오래 걸리는 판별과 LLM 처리는 워커가 맡고, 재시도·실패 처리·멱등성은 큐와 워커 사이에서 다룹니다.

### 핵심 문장 추천 흐름 (REV-06)

1. 앱이 OCR한 결과(`clientOcr`, [ADR 0032](../dev/decisions/0032-ocr-on-device.md))로 워커가 페이지 문장 목록을 만들고, OpenCV로 형광펜·밑줄 문장을 찾는다.
2. LLM에는 **표시 정보 없이** OCR 문장 목록만 주고, 페이지의 핵심 문장을 순위대로 최대 4개 고르게 한다.
3. 고른 순위와 프롬프트 버전을 `PAGE_SENTENCES`에 저장한다.
4. API는 그 순위에서 표시한 문장과 겹치는 것을 빼고 위에서부터 2개를 `recommended`로 준다(P-REV-02).

표시를 모르는 채로 고르게 하는 이유는 [ADR 0007](../dev/decisions/0007-recommend-without-marks.md).


## 주요 설계 결정

대안을 비교해 고른 결정은 [`decisions/`](../dev/decisions/README.md)에 한 파일씩 남긴다(OCR 위치, 표시 판별, 작업 큐, 데이터베이스 등).

## 모듈 경계

목표: 기능 하나를 바꿔도 다른 기능이 깨지지 않게 한다. AI가 작업해도 지켜지도록 **테스트로 검사한다**: 모듈 사이는 Spring Modulith, 모듈 안쪽은 ArchUnit([ADR 0008](../dev/decisions/0008-module-boundary-check.md)).

여기서 "모듈"은 `server/CLAUDE.md`의 기능 패키지 하나(book, session, photo, review, highlight, action ...)다.

- **자기 모듈 안에서는** JPA, Repository, 엔티티를 평소처럼 쓴다. 같은 모듈 안의 `@ManyToOne` 같은 연관관계도 괜찮다.
- **다른 모듈은 그 모듈이 공개한 것만 쓴다.** 공개 서비스(인터페이스)와 결과 record(DTO), 이벤트. 다른 모듈의 Repository, 엔티티, `infra`를 가져다 쓰지 않는다. 공개할 타입(서비스 인터페이스·record·이벤트)은 **모듈 최상위 패키지**에 둔다(예: `com.chaekmeokja.highlight.HighlightQuery`, `com.chaekmeokja.review.ReviewCompleted`). 하위 패키지(`api`, `application`, `domain`, `infra`)는 모듈 내부다.
- **모듈을 넘는 참조는 ID 값으로만** 둔다(`Long sessionId`). 모듈을 넘는 JPA 연관관계는 만들지 않는다.
- **후속 처리는 이벤트로** 잇는다. 예: review가 "되짚어 보기 완료"를 발행하면 action(해보기 제안)과 reminder(복습 일정)가 받아서 처리한다. review는 action·reminder를 모른다.
- `common`은 누구나 쓸 수 있고, `common`은 다른 모듈을 모른다. `common`만 열린 모듈(`@ApplicationModule(type = Type.OPEN)`)이라 하위 패키지까지 공개된다. 대신 `common`이 다른 기능 모듈을 참조하면 ArchUnit 규칙이 막는다.
- 순환 참조를 만들지 않는다.
- 모듈 하나의 테스트는 가능하면 `@ApplicationModuleTest`로 그 모듈만 띄운다. 다른 모듈은 목으로 바꾸지 않는다(목은 바깥 경계에만, `docs/dev/testing.md`).

예: action이 문장을 읽어야 할 때

```java
// ❌ highlight의 내부를 직접 씀
private final HighlightRepository highlightRepository;
List<Highlight> hs = highlightRepository.findBySessionId(sessionId);

// ✅ highlight가 공개한 것만 씀
public interface HighlightQuery {               // highlight 모듈 최상위 패키지에 둠(공개)
    List<HighlightSummary> findBySession(Long sessionId);  // 엔티티 대신 record
}
private final HighlightQuery highlightQuery;    // action 모듈 안
```

이렇게 하면 highlight는 `HighlightQuery`의 모양만 지키면 안의 엔티티·테이블을 바꿔도 action이 깨지지 않는다.

## 작업 처리 정책

| ID | 정책 | 값 | 이유 |
| --- | --- | --- | --- |
| P-JOB-01 | 분석 작업 제한 시간 | 사진 1장당 60초 | 넘으면 실패로 보고 재시도한다 |
| P-JOB-02 | 분석 재시도 | 재시도 최대 3회(처음 포함 4번), 30초·2분·10분 뒤([ADR 0011](../dev/decisions/0011-job-queue-lease.md)) | 일시적 오류는 넘기고, 계속 실패하면 낮은 인식으로 처리해 REV-08 화면을 띄운다 |
| P-JOB-03 | LLM 실패 시 | 추천 문장·액션 없이 진행, 감지된 문장은 원문대로 보여 준다 | LLM이 없어도 문장을 남기는 핵심 흐름은 돌아가야 한다 |
