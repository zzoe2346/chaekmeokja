# Plan: 내 문장 목록·검색·상세·고치기·연관 있는 문장

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- review-look-back이 `highlights`(V9)·`Highlights`·`ReviewCompleted`(트랜잭션 안 `publishEvent`, 받는 쪽 없음)·`page_sentences`를, action-suggest가 `Highlights.confirmedOf`·`refs`·`HighlightRef`(bookId 없음)·Anthropic SDK(`action/infra`, `chaekmeokja.llm.base-url`)를 만들었다. photo-capture가 `processing_jobs`·`JobQueue`를 만들었다.
- 내 문장 API가 없다. `highlightCount`는 0, `recentHighlights`는 빈 배열. Modulith 이벤트 기록(`event_publication`)이 없다.
- 열린 PR 없음. 먼저 머지돼야 하는 PR 없음.

## Shape

- `V11__highlight.sql`: `pg_trgm`, `highlights` 칸 다섯(`book_id` 채운 뒤 `NOT NULL`)과 인덱스 셋, `processing_jobs.highlight_id`·CHECK·부분 유일 인덱스·`image_id` null 허용, `ai_correction_usage`, `event_publication`(Modulith 2.1 스키마). 단위 1에서 모두 만든다.
- highlight: `HighlightController`(여섯 API), `HighlightQueryService`·`HighlightEditService`·`AiCorrectionService`, `ReviewCompleted` 리스너, `TextCorrector`(application)·`AnthropicTextCorrector`(infra). 인터페이스 `HighlightActions`·`HighlightContexts`. 공개 더함: `Highlights.recent`·`countByBook`·`countBySession`, `HighlightRef.deleted`.
- book: `BookHighlightCounts`(인터페이스), `Books.idsMatching`. session: `Sessions.bookIdOf`. job: `JobQueue.enqueueEmbedHighlight`. review: `HighlightContexts` 구현. action: `HighlightActions` 구현, 출처 줄 `deleted`. library: 세 칸 채우기. common: Anthropic 클라이언트 빈을 `common/config`로.
- 설정: spec "설정" 표 열 개. 의존성 `spring-modulith-starter-jdbc`.
- 테스트 도우미(더하기만): 가짜 Anthropic HTTP 서버의 교정용 짝(`FakeTextCorrector`)과 바탕 클래스, 문장 만들기 도우미, 임베딩 넣기(SQL). 서버 클래스를 import하지 않는다(테스트 커밋이 구현 없이 컴파일).

## Verify

- 전체: `cd server && ./gradlew test`
- 단위별: `./gradlew test --tests 'com.chaekmeokja.acceptance.highlight.*'`, 단위 8은 `--tests 'com.chaekmeokja.ModularityTest' --tests 'com.chaekmeokja.ArchitectureRulesTest' --tests 'com.chaekmeokja.*DirectionTest'`도

## Units

### 1. 남긴 문장을 모아 보고 검색한다
- Branch: highlight-list
- Depends on: none
- Done when: MY-01, MY-02
- Tests: V1, V2, V3, V4, V5, V6, V7, V8, V9, V10, V11, V12, V13, V14
- Touches: highlight api·application·domain, 마이그레이션 V11, book 공개(`idsMatching`), session 공개(`bookIdOf`), review(`confirm` 호출 그대로), common 정책 설정
- Risk: 권한, 자원소모, 스키마변경
- Size: L

### 2. 문장 하나를 해보기와 함께 자세히 본다
- Branch: highlight-detail
- Depends on: 1
- Done when: MY-03
- Tests: V15, V16, V17, V18, V19
- Touches: highlight api·application(`HighlightActions`), action application(구현)
- Risk: 권한
- Size: S

### 3. 문장을 직접 고치면 임베딩 작업이 등록된다
- Branch: highlight-edit
- Depends on: 2
- Done when: MY-05(고치기), MY-04(고침 뒤 작업 등록)
- Tests: V31, V32, V33, V34, V35, V36, V37, V38, V39, V40, V41, V60, V61
- Touches: highlight api·application, job 공개(`enqueueEmbedHighlight`)·infra, common 정책·app-config
- Risk: 동시성, 중복, 권한
- Size: M

### 4. 되짚어 보기를 마치면 문장마다 임베딩 작업이 등록된다
- Branch: highlight-embed-on-review
- Depends on: 3
- Done when: MY-04(완료 뒤 작업 등록)
- Tests: V27, V28, V29, V30
- Touches: highlight application(리스너), build 의존성(`spring-modulith-starter-jdbc`), application 설정
- Risk: 작업유실, 중복
- Size: S

### 5. 연관 있는 문장을 함께 본다
- Branch: highlight-similar
- Depends on: 4
- Done when: MY-04(찾기)
- Tests: V20, V21, V22, V23, V24, V25, V26, V64
- Touches: highlight api·application·domain(쿼리)
- Risk: 권한
- Size: S

### 6. 서재와 책에서 문장 수와 최근 문장을 본다
- Branch: highlight-library
- Depends on: 5
- Done when: LIB-01·04(칸)
- Tests: V58, V59
- Touches: highlight 공개(`recent`·`countByBook`·`countBySession`), book(`BookHighlightCounts`), library application
- Risk: none
- Size: S

### 7. 문장을 지우고, 해보기 출처는 "지운 문장"으로 보인다
- Branch: highlight-delete
- Depends on: 6
- Done when: MY-05(지우기)
- Tests: V42, V43, V44, V45
- Touches: highlight api·application, highlight 공개(`HighlightRef.deleted`), action api·application(출처 줄)
- Risk: 권한
- Size: M

### 8. AI로 고치기를 미리 본다
- Branch: highlight-ai-correction
- Depends on: 7
- Done when: MY-05(AI로 고치기), P-MY-02·03·04
- Tests: V46, V47, V48, V49, V50, V51, V52, V53, V54, V55, V56, V57, V62, V63
- Touches: highlight api·application·infra(`TextCorrector`), review application(`HighlightContexts`), common config(Anthropic 클라이언트), action infra(빈을 옮김)
- Risk: 외부호출, 자원소모, 동시성, 데이터노출
- Size: M

## App-only

- 4줄 자르기, 바뀐 글자 강조, 빈 상태 문구, 임베딩이 없을 때 연관 영역 숨기기(spec 머리말 "앱 몫")

## Rejected

- API별로 자르기(목록 API만, 테이블만): 단위가 혼자 테스트되지 않는다
- 마이그레이션을 단위마다 나누기: spec "데이터"가 V11 하나로 적었고, 나누면 번호가 셋 넘게 는다
- 교정 가짜를 서버 `TextCorrector`를 구현한 빈으로: 테스트 커밋이 구현 형 없이 컴파일되지 않는다(action-suggest report Changes)

## Deferred

- spec Deferred 그대로(워커 `embed_highlight` 처리, `similar-min-score` 조정, 복습 문장 지움, 완전 삭제, 형태소 검색, 공통 요청 제한, 실제 LLM 테스트, 이벤트 기록)
