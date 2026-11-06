# Plan: 사진 등록, 업로드, 분석 작업 등록

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state

- `photo`·`job` 모듈과 사진 표가 없다. 마이그레이션은 `V7__reading_sessions.sql`까지. 서버에 S3 의존성이 없다.
- session: `SessionView`·`OpenSession`의 `photoCount`는 0 고정, 끝내기·자동 종료는 늘 `done`, `BookDeletedListener`가 그 책의 세션을 지운다. `TestcontainersConfiguration`(채점 파일)은 PostgreSQL만 띄운다.
- 열린 PR 없음. 먼저 머지돼야 하는 PR 없음.

## Shape

- `V8__photos_and_jobs.sql`: `reading_sessions.photo_count`, `page_images`, `processing_jobs`, `storage_deletions`(spec "데이터"). 단위 1에서 표 셋을 모두 만든다.
- session 공개에 더함: `Sessions.addPhoto(userId, sessionPublicId, replacing)` → 세션 내부 ID를 돌려준다. 이벤트 `SessionsDeleting(List<Long> sessionIds)`. `SessionStatus.REVIEWING`.
- job 공개: `JobQueue`(`enqueueAnalyzePhoto(imageId)`, `cancelFor(imageId)`, `cancelForImages(ids)`). 내부 `ProcessingJob`.
- photo 내부: `PageImage` 엔티티(`markQueued`, `replaceBy`, `changePageNumber`), `PhotoService`, `PhotoController`, `PhotoStorage`(presign PUT, HEAD, DELETE, `infra`의 S3 구현), `StorageDeletion` + 예약 작업, `SessionsDeleting` 리스너.
- 설정: `chaekmeokja.storage.{endpoint, region, bucket, access-key, secret-key}`(`.env`의 `S3_*`), 정책 `photo-max-bytes`, `photo-upload-url-ttl`, `photo-client-ocr-max-bytes`, `storage-deletion-interval`, `storage-deletion-batch`.
- 테스트 저장소: `acceptance/support`에 SeaweedFS 컨테이너 도우미를 더하고 `AcceptanceTest`에 속성 등록을 더한다(채점 파일은 고치지 않는다).
- 의존: photo → session, photo → job, library → session → book.

## Verify

- 전체: `cd server && ./gradlew test`
- 단위별: `./gradlew test --tests 'com.chaekmeokja.acceptance.photocapture.*'`, 단위 3은 `--tests 'com.chaekmeokja.acceptance.sessionreading.*'`도, 단위 4는 `--tests 'com.chaekmeokja.ModularityTest' --tests 'com.chaekmeokja.ArchitectureRulesTest'`도

## Units

### 1. 열린 세션에 사진을 등록하고 받은 주소로 올린다
- Branch: photo-register
- Depends on: none
- Done when: CAP-01, "남의 세션·사진에는 닿지 않는다"(등록)
- Tests: V1, V3, V4, V31
- Touches: photo(새 모듈 api·application·domain·infra), session 공개 인터페이스·domain, 마이그레이션 V8, common 정책 설정, build.gradle.kts(S3), test support(저장소 컨테이너)
- Risk: 외부호출, 자원소모, 권한
- Size: M

### 2. 같은 사진을 다시 보내도 하나, 세션당 50장까지
- Branch: photo-idempotency-limit
- Depends on: 1
- Done when: CAP-05(같은 키), P-CAP-04
- Tests: V5, V6, V7, V8, V12, V14, V15
- Touches: photo application·domain, session application
- Risk: 중복, 동시성
- Size: M

### 3. 사진이 있는 세션은 끝나면 되짚어 보기로 간다
- Branch: session-reviewing
- Depends on: 2
- Done when: SES-03·04, CAP-05(끝난 세션에 늦게 온 사진)
- Tests: V9, V10, V11, V25, V26, V27, V28
- Touches: session application·domain, library(서재 `openSession.photoCount`는 session 값을 그대로)
- Risk: 동시성, 시간
- Size: M

### 4. 올렸다고 알리면 분석 작업이 큐에 들어간다
- Branch: photo-upload
- Depends on: 3
- Done when: CAP-04
- Tests: V2, V20, V21, V34
- Touches: job(새 모듈), photo api·application·infra (모듈 경계를 넘음: photo → job)
- Risk: 외부호출, 중복, 동시성
- Size: M

### 5. 사진의 쪽수를 고친다
- Branch: photo-page-number
- Depends on: 4
- Done when: CAP-06, "남의 세션·사진에는 닿지 않는다"(완료 통보·쪽수)
- Tests: V23, V32, V33
- Touches: photo api·application·domain
- Risk: 권한
- Size: S

### 6. 되짚어 보기에서 사진을 다시 찍는다
- Branch: photo-retake
- Depends on: 5
- Done when: REV-08, P-CAP-04(다시 찍기는 세지 않음)
- Tests: V13, V16, V17, V18, V19, V22, V24
- Touches: photo application·domain, job 공개 인터페이스(`cancelFor`), session application(세지 않기)
- Risk: 동시성, 부분실패
- Size: M

### 7. 책을 지우면 사진·작업·파일이 함께 치워진다
- Branch: photo-book-delete
- Depends on: 6
- Done when: LIB-05
- Tests: V29, V30
- Touches: session application(이벤트), photo application·infra(리스너, 예약 작업), job 공개 인터페이스, docs(common 문서·로드맵)
- Risk: 외부호출, 부분실패, 시간
- Size: M

## App-only

- CAP-02(썸네일 다시 찍기), CAP-03(흐림 판정), P-CAP-01·02·05·06: 앱 안에서 끝난다
- 업로드 재시도(P-CAP-03)의 앱 쪽 큐와 오프라인 보관

## Rejected

- 표만 만드는 단위, API만 만드는 단위: 혼자 테스트할 수 없다.
- 다시 찍기를 등록 단위에 함께: 잠금·작업 지우기·파일 지우기가 얽혀 한 층이 L이 된다.
- 저장소를 목으로: spec Verify가 실제 SeaweedFS에 올리기를 요구한다.

## Deferred

- spec Deferred 그대로(`SESSION_CLOSED`, 다시 찍기 때 결과·임시 저장 지우기, 큐 가져가기, 계정 완전 삭제, 오래 남은 `registered` 정리, 계속 실패하는 파일 지우기 알림, 원본 보기)
- 옛 폴더 `docs/work/2026-10-30-session-capture` 지우기: 다른 작업 폴더는 `/ship` 검사 3이 막는다
