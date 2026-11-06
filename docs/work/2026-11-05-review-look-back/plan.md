# Plan: 되짚어 보기 조회·임시 저장·완료

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- photo-capture(#90~#97)가 `page_images`·`processing_jobs`·`storage_deletions`(V8), `Sessions.addPhoto`, 다시 찍기, `SessionsDeleting`, `PhotoStorage`(presign PUT·HEAD·DELETE)를 만들었다. `review`·`highlight`·`event` 모듈은 없다.
- `ErrorCode`에 `SESSION_CLOSED`·`REVIEW_NOT_READY`·`INVALID_SELECTION`·`IDEMPOTENCY_*`가 이미 있다. `/library`의 `pending`은 빈 배열, `pendingTotal` 0 고정.
- 열린 PR 없음. 먼저 머지돼야 하는 PR 없음.

## Shape

- `V9__review.sql`: `reading_sessions.review_completed_at`, `page_sentences`, `review_drafts`, `highlights`, `idempotency_keys`(spec "데이터"). 단위 1에서 모두 만든다.
- review(새 모듈): `PageSentence`(읽기 전용 엔티티), 문장 규칙(`MarkGroups`·추천 계산), `ReviewDraft`, `ReviewService`, `ReviewController`, `PhotoReplaced` 리스너. 공개 `Reviews.draftedPhotoCounts(sessionIds)`, 이벤트 `ReviewCompleted(userId, sessionId, highlightIds)`.
- photo 공개에 더함: `Photos.forSession(sessionId)`·`Photos.find(userId, photoPublicId)`·`changePageNumber`, 이벤트 `PhotoReplaced(imageId)`, `GET /photos/{id}/image`(`PhotoStorage.presignGet`).
- session 공개에 더함: `lockForReview`, `completeReview`, `reviewing(userId, limit)`, `reviewingCount(userId)`. `addPhoto`가 마친 세션에 `SESSION_CLOSED`.
- highlight(새 모듈): `Highlights.confirm(...)`, `Highlights.forSession(sessionId)`. event(새 모듈): `Idempotency`.
- 설정 더함: `review-recommended-max`, `review-manual-texts-max`, `photo-view-url-ttl`, `idempotency-ttl`, `library-pending-limit`.
- 테스트 도우미: `acceptance.support`에 워커처럼 `page_sentences`와 사진 상태를 쓰는 도우미(더하기만).
- 의존: review → photo·session·highlight·event, photo → session, library → review·session·book.

## Verify

- 전체: `cd server && ./gradlew test`
- 단위별: `./gradlew test --tests 'com.chaekmeokja.acceptance.reviewlookback.*'`, 단위 1·7은 `--tests 'com.chaekmeokja.ModularityTest' --tests 'com.chaekmeokja.ArchitectureRulesTest' --tests 'com.chaekmeokja.*DirectionTest'`도, 단위 4는 `--tests 'com.chaekmeokja.review.*'`도

## Units

### 1. 세션의 사진을 표시한 문장·추천과 함께 본다
- Branch: review-read
- Depends on: none
- Done when: REV-01(조회), REV-02·03, REV-06, REV-08(조회에서 이전 사진 빠짐)
- Tests: V1, V2, V3, V4, V5, V6, V7, V50
- Touches: review(새 모듈 api·application·domain), photo 공개 인터페이스, 마이그레이션 V9, common 정책 설정, test support(워커 흉내 도우미)
- Risk: 권한, 자원소모
- Size: M

### 2. 다른 문장 전체와 원본 사진을 본다
- Branch: review-sentences-image
- Depends on: 1
- Done when: REV-14, REV-07
- Tests: V9, V10, V11
- Touches: review api·application, photo api·application·infra(GET 서명)
- Risk: 권한, 외부호출
- Size: S

### 3. 사진마다 고른 것을 임시 저장하고 이어서 한다
- Branch: review-draft
- Depends on: 2
- Done when: REV-04·05·10·13(PUT), REV-08(다시 찍으면 결과 지움), "남의 세션·사진에는 닿지 않는다"(다른 문장·원본·PUT)
- Tests: V8, V12, V13, V14, V15, V16, V17, V18, V20, V42, V48
- Touches: review api·application·domain, photo 공개 인터페이스·application(`PhotoReplaced`, `changePageNumber`), session 공개 인터페이스(PUT의 세션 잠금)
- Risk: 동시성, 자원소모, 권한, 부분실패
- Size: M

### 4. 마치면 고른 문장이 내 문장이 된다
- Branch: review-complete
- Depends on: 3
- Done when: REV-12(확정), REV-01(분석 중이면 못 마침), "남의 세션·사진에는 닿지 않는다"(조회·PUT·완료)
- Tests: V22, V23, V24, V25, V26, V27, V28, V29, V30, V39, V40, V47, V49
- Touches: highlight(새 모듈), review api·application, session 공개 인터페이스·domain(`lockForReview`, `completeReview`)
- Risk: 부분실패, 작업유실, 데이터노출, 동시성
- Size: L

### 5. 마친 세션은 닫힌다
- Branch: review-closed
- Depends on: 4
- Done when: CAP-05, REV-12(이미 마친 세션에 다시 보내면 같은 응답)
- Tests: V19, V21, V32, V37, V41, V43
- Touches: session application(`addPhoto`), review application, highlight 공개 인터페이스(`forSession`)
- Risk: 동시성, 중복, 부분실패
- Size: M

### 6. 같은 키로 두 번 눌러도 한 번만
- Branch: review-idempotency
- Depends on: 5
- Done when: REV-12(같은 `Idempotency-Key`)
- Tests: V31, V33, V34, V35, V36, V38
- Touches: event(새 모듈), review application
- Risk: 중복, 동시성, 시간
- Size: M

### 7. 서재에서 마치지 않은 되짚어 보기를 이어서 한다
- Branch: library-pending
- Depends on: 6
- Done when: REV-13(`pending`)
- Tests: V44, V45, V46
- Touches: library application·api, session 공개 인터페이스(`reviewing`, `reviewingCount`), review 공개 인터페이스(`draftedPhotoCounts`), docs(common 문서·로드맵)
- Risk: 자원소모, 권한
- Size: S

## App-only

- 화면 동작: S08 A안, 나누기 버튼, 글자를 못 읽은 사진 안내, 오프라인 안내, "N장 올리는 중"(REV-15의 앱 쪽)
- P-REV-05(문장 길이 구간), 화면 지표(펼침 비율)

## Rejected

- 표만 만드는 단위, API만 만드는 단위: 혼자 테스트할 수 없다.
- 완료와 장부를 한 단위로: 확정 규칙, 닫힌 세션, 장부가 얽혀 한 층이 너무 커진다. 장부 없이도 세션 잠금과 "이미 마쳤으면 다시 만들기"로 결과가 하나다.
- 권한 검사(V47~V49)를 마지막 단위에: 앞 단위가 이미 막아 구현 전에도 통과하므로, API가 모두 생기는 단위에 둔다.

## Deferred

- spec Deferred 그대로(`ReviewCompleted` 받는 쪽과 `event_publication`, 늦은 `registered` 사진, 장부 청소 예약 작업, `pending`의 `action` 줄, 내 문장 API, 실제 워커, 지표)
- 옛 폴더 `docs/work/2026-10-30-review` 지우기와 `work/README.md` 옛 형식 표의 줄: 다른 작업 폴더는 `/ship` 검사 3이 막는다
