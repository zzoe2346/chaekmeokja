# Report: 되짚어 보기 조회·임시 저장·완료

plan: [plan.md](plan.md) · Stack: #100~#107

Stopped: ship: PR #104 검사 V
<!-- 스킬이 멈추면 `<스킬>: <이유>`로 바꾼다(예: `ship: PR #82 검사 2`). /queue가 이 줄을 보고 다시 꺼내지 않는다. 이어 가면 none으로 -->
Reviewed: none
<!-- 몰아 보기에서 사람이 보면 날짜로 바꾼다(docs/work/README.md "몰아 보기") -->

## Read first
- design: 직접 입력은 사진당 10개까지 (spec Decisions, 위험: 자원소모)
- design: 조회의 `pollAfterMs`는 `queued`·`processing`일 때만, `ETag`·`304` (spec Decisions, 위험: 자원소모)
- design: 외 2개는 spec Decisions
- ship: 검사 V FAIL — V40 테스트(`review/ReviewCompletedEventTest`, PR #104 테스트 커밋 1cba146)의 `@DisplayName`이 `ADR 0013 V40 …`로 시작해 `<기능 ID> V<번호>` 형식에 맞지 않는다. CI에서는 실행·통과했다. 고치려면 테스트 커밋의 이름을 `REV-12 V40 …`로 다시 써야 해서(판정 줄, 검사 2) 사람이 정한다. 나머지 검사는 통과(Verify 49/50, 층마다 red)
- slice: 단위가 일곱 개다. 완료·닫힌 세션·장부(4~6)와 조회·임시 저장(1~3)을 두 폴더로 나눴어야 했다
<!-- 사람이 뒤집을 만한 것만, 다섯 줄까지(실패한 채 올린 것, spec과 부딪힌 것은 이 수에 넣지 않는다): spec Decisions의 (위험: …, 묻지 않음)·(코드 모양)·(바꾸기) 결정(/slice가 세 줄까지 옮긴다), 앱이 보는 동작이 spec과 달라진 것, kept한 위험 중 큰 것, 실패한 채 올린 것, spec·마이그레이션을 바꿔야 할 것 같은 것, 폴더를 나눴어야 했던 것 -->

## Assumptions
- review-idempotency: 장부 줄이 `processing`이면 지문을 보기 전에 409 `IDEMPOTENCY_IN_PROGRESS`다. 지문 비교는 `done` 줄에서만 한다 (spec 장부 1번의 순서를 이렇게 읽었다) (위험: 중복)
- review-idempotency: `begin` 뒤 줄이 그 사이 지워졌으면 409 `IDEMPOTENCY_IN_PROGRESS`(앱이 다시 보내면 처음부터) (위험: 중복)
- review-complete: 고른 범위가 추천 문장을 덮으면(한 문장이 아니어도) 그 추천은 고른 것으로 보고 `dismissed`로 남기지 않는다 (spec "고르지 않은 추천마다 하나")
- review-complete: `ReviewCompleted.highlightIds`는 내부 ID, 응답 `highlightIds`는 `hl_` 공개 ID다
- review-draft: PUT 본문의 `selections`·`manualTexts`가 없으면 빈 배열, `skipped`가 없으면 `false`로 본다. `skipped`와 고른 것이 함께 오면 422 `VALIDATION_FAILED`
- review-draft: `ETag`는 응답 본문의 SHA-256(강한 ETag)이다. 304에도 조회 쿼리는 다 돈다(전송량만 준다) (위험: 자원소모)
- review-sentences-image: `GET /photos/{id}/sentences`는 `ready` 사진만 문장을 주고 `low_ocr`·`failed`는 `[]`다 (조회의 "ready가 아닌 사진은 배열이 빈다"와 맞춤)
- slice: 표 넷과 `review_completed_at`을 단위 1의 `V9__review.sql` 하나에 모두 둔다 (spec "데이터"가 마이그레이션 하나로 적었다)
- slice: 완료 단위(4)는 `Idempotency-Key`의 형식만 검사하고, 장부는 단위 6에서 더한다. 그 사이에는 세션 잠금과 "이미 마쳤으면 다시 만들기"가 중복을 막는다 (위험: 중복)
- slice: 권한 Verify(V47~V49)는 그 API가 모두 생기는 단위에 둔다(V48은 3, V47·V49는 4) (마지막 단위에 두면 구현 전에도 통과한다)
<!-- spec에 답이 없어 정한 것. 위험에 걸리면 끝에 (위험: <이름>) -->

## Changes
- review-complete: plan에서 단위 5였던 V19·V21·V43을 이 층으로 당겼다(완료 API가 여기서 생겨, 단위 5에 두면 구현 전에도 통과한다)
- review-complete: 이 층에서는 이미 마친 세션에 완료를 다시 보내면 409 `INVALID_STATE`다. 같은 응답 다시 만들기는 단위 5(V32)
- review-draft: `Photos.changePageNumber(userId, photoPublicId, pageNumber)`·이벤트 `PhotoReplaced`, `Sessions.lockForReview`를 더했다. `lockForReview`는 세션을 잠그고 돌려주기만 하고, 상태 검사는 PUT·완료가 각자 한다
- review-sentences-image: photo 공개에 `Photos.find(userId, photoPublicId)`를 더했다(다른 문장이 사진을 찾게). `PhotoStorage.presignGet`을 더했다
- review-read: session 공개에 `findForReview(userId, sessionPublicId)`·`ReviewSession`을 더했다(조회가 세션 상태 검사 없이 내부 ID를 얻게). spec "세션 쪽 바뀌는 것"에 없던 읽기 메서드다
- review-read: photo 공개 `Photos.forSession`이 `PhotoRef`(내부 ID·공개 ID·`shotOrder`·`pageNumber`·상태)를 준다
- library-pending: session 공개에 `ReviewingSession`, photo 공개에 `Photos.forSessions`, book 공개에 `Books.titles(bookIds)`를 더했다(plan Touches에 book 없음). app-config에 `reviewManualTextsMax`를 더했다(spec 정책 표 "앱에 내려줌: 예")
- library-pending: 옛 폴더 `2026-10-30-review`와 README 줄은 지우지 않고 줄에 "옮김"만 적었다(plan Deferred, 검사 3). `server/CLAUDE.md`는 `event/`·`highlight/` 설명이 맞아 그대로 뒀다. screens.md의 S07·S09 줄은 옛 폴더를 가리키지 않아 그대로다
<!-- plan과 달라진 것. Touches 밖을 고친 것 포함 -->

## Risk decisions
<!-- 리뷰 지적과 Verify 밖 위험. 고친 것까지 전부 -->

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 부분실패: 워커가 쓴 `idx`에 빈 곳이 있으면 조회가 500 | Medium | fixed | 범위의 글을 `idx`로 골라 잇는다 | review-read |
| 권한: 남의 세션 조회 404 테스트가 이 층에 없음 | Low | kept | 단위 4의 V47이 본다 | review-read |
| 자원소모: 조회의 크기 | Low | kept | 사진 50장 상한, 문장은 IN 쿼리 한 번 | review-read |
| 스키마변경: `page_sentences`는 워커가 쓰는 표 | Low | kept | 새 표와 null 칼럼뿐. 워커 영향은 PR에 적는다 | review-read |
| 권한: 다른 문장·원본 보기의 남의 사진 404 테스트가 이 층에 없음 | Medium | kept | 코드는 소유자 조건으로 막는다. 단위 3의 V48이 본다 | review-sentences-image |
| 시간: `expiresAt`은 주입 시계, 서명은 SDK 시계 | Low | kept | 운영은 같은 시스템 시계다 | review-sentences-image |
| 부분실패: 사진 삭제 쿼리의 `clearAutomatically`가 부른 쪽 엔티티를 떼어 냄 | Medium | fixed | 옵션을 뺐다 | review-draft |
| 동시성: 같은 세션 PUT 겹침·PUT과 다시 찍기 겹침 | Medium | kept | 둘 다 세션 행 → 사진 행 순서로 잠근다. 겹침 테스트는 Verify 밖 | review-draft |
| 부분실패: 422면 쪽수도 안 바뀌는지 | Medium | kept | 한 트랜잭션이고 쪽수 검사는 쓰기 전에 끝난다 | review-draft |
| 자원소모: `selections` 개수 상한이 파싱 전에 없음 | Medium | kept | 겹치지 않아야 하므로 문장 수를 넘으면 422다. 500이나 데이터 어긋남은 없다 | review-draft |
| 자원소모: 304에도 조회를 다 만든다 | Medium | kept | spec은 전송량만 요구한다 | review-draft |
| `manualTexts`에 공백만 있는 글 | Low | kept | spec은 1~500자뿐이다 | review-draft |
| 중복: 이 층은 장부 없이 세션 잠금만, 재시도는 409 | Medium | kept | 문장은 한 번만 생긴다. 같은 응답은 단위 5·6이 같은 스택에서 맡는다 | review-complete |
| 부분실패: 409로 롤백되면 만료 닫기도 되돌려진다 | Low | kept | 다음 호출이 다시 닫는다 | review-complete |
| 권한: `completeReview`가 사용자·상태를 다시 보지 않음 | Low | kept | 내부 ID만 받고 잠근 트랜잭션의 호출처 하나다 | review-complete |
| 완료가 빈 문장표의 범위를 방어하지 않음 | Low | kept | PUT이 분석 끝 사진의 범위를 문장 수로 막는다 | review-complete |
| 중복: 다시 만든 응답의 `highlightIds` 순서(내부 ID 순) | Medium | kept | 확정 행을 응답 순서대로 넣으므로 ID 순이 같다. 사진 여러 장의 재응답 순서는 테스트 밖 | review-closed |
| 마친 세션에 다시 찍기도 `SESSION_CLOSED` | Low | kept | spec대로다. 테스트는 새 사진만 | review-closed |
| 완료 javadoc에 마친 세션 200이 없음 | Low | fixed | 주석을 고쳤다 | review-closed |
| 작업유실: 서버가 죽으면 `processing` 줄이 24시간 남아 그 키는 409 | Medium | kept | 앱은 새 키로 다시 보내면 마친 세션 재응답이나 새 처리를 받는다. 청소 작업은 spec Deferred | review-idempotency |
| 중복: `complete`가 0행 갱신을 보지 않음 | Medium | kept | 데이터는 세션 잠금으로 한 번만 생기고, 장부가 없으면 ADR 0010 7번 재응답이 같은 본문을 준다 | review-idempotency |
| 부분실패: `release` 실패가 원래 응답을 가림 | Medium | fixed | `release` 예외를 원래 예외에 붙이고 원래 예외를 던진다 | review-idempotency |
| 자원소모: 서재 홈 `pending` 크기 | Medium | kept | `library-pending-limit` 20줄, 세션·사진·임시 저장·제목을 IN 쿼리 한 번씩 | library-pending |
| 동시성: `pending`과 `pendingTotal`을 따로 읽음 | Low | kept | `find`의 한 트랜잭션 안이고 READ COMMITTED라 한 줄 어긋나도 다시 열면 맞는다 | library-pending |
| 책 제목이 없으면 `bookTitle` null | Low | kept | 책을 지우면 세션도 함께 지운다(`SessionsDeleting`) | library-pending |
| `Photos` javadoc 자리 어긋남 | Low | fixed | 선언 순서를 고쳤다 | library-pending |
| 추천 순위 동률을 `idx` 순으로 | Low | kept | spec에 없음, 워커는 순위를 겹치지 않게 쓴다 | review-read |
<!-- Severity: 리뷰 등급 High·Medium·Low. High를 kept로 두면 /ship이 멈춘다 -->

## Not tested
- library-pending: 만료로 닫힌 세션이 `pending`에 나오는 것, 다시 찍은 사진의 임시 저장이 남은 수에서 빠지는 것, 책 제목이 없을 때
- review-idempotency: 지문이 다른 `processing` 요청의 409 우선, 5xx 때 줄 지움, 만료된 `processing` 줄 덮기와 정확히 24시간 경계
- review-closed: 마친 세션에 다시 찍기, 재응답의 `sentenceCount`·`next`, 재응답이 이벤트를 다시 내지 않는 것, 자동 마감된 세션에 새 사진
- review-complete: `failed` 사진이 섞인 완료, 완료 중간 예외 때 문장 롤백, 계정 삭제 때 `highlights.user_id` FK, V21이 잠금 없이도 통과하는 타이밍인지
- review-draft: 같은 사진 PUT 동시, PUT과 다시 찍기 동시, 422 때 쪽수 보존, 빈 `selections`·문자열 `pageNumber`·객체가 아닌 본문, 문장 0개 `low_ocr`·`failed` 사진의 선택 422, `updatedAt` 갱신
- review-sentences-image: 서명 주소의 실제 유효 시간(`X-Amz-Expires`)과 만료 뒤 GET 실패, `low_ocr`·`failed`의 다른 문장 응답, 원본 보기가 세션 상태를 따지지 않는 것
- review-read: 서로 다른 `mark_group`이 `idx`상 바로 이어지는 경우, `mark_type`이 섞인 묶음의 `markType`(첫 문장 값)
- review-read: `registered`·`queued` 사진의 `sentenceCount` 0(같은 길의 `processing`·`registered`만 본다), 추천 상한이 설정값을 따르는지(기본값 2만)
<!-- 테스트가 확인하지 않는 것(틀려도 통과할 것). 리뷰 ①에서 -->
