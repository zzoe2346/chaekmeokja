# Report: 사진 등록, 업로드, 분석 작업 등록

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first

- design: 다시 찍기는 등록 때 이전 사진을 잠가 `replaced`로 바꾸고 이전 작업을 지운다 (spec Decisions, 위험: 동시성)
- design: 업로드 확인은 서명에 길이·타입, 완료 때 트랜잭션 밖 HEAD (spec Decisions, 위험: 외부호출)
- design: 외 5개는 spec Decisions
- slice: 단위가 7개다. 등록·업로드(CAP)와 다시 찍기·책 지우기는 폴더를 둘로 나눴어야 했다
- slice: spec "같이 고칠 문서"의 옛 폴더 `docs/work/2026-10-30-session-capture` 지우기는 하지 않는다. 다른 작업 폴더를 고치면 `/ship` 검사 3이 막는다. 사람이 따로 지운다

## Assumptions

- slice: 저장소 설정 키는 `chaekmeokja.storage.{endpoint, region, bucket, access-key, secret-key}`로, 기본값은 `.env`의 `S3_*`와 compose 기본값 (spec은 `chaekmeokja.storage.*`만 적음)
- slice: 테스트 저장소 컨테이너는 채점 파일 `TestcontainersConfiguration` 대신 `acceptance/support`에 더한 도우미가 띄운다 (채점 파일은 고칠 수 없다)
- slice: 표 셋은 단위 1의 V8 하나에 모두 만든다 (spec이 마이그레이션 하나로 정함)
- 1: 업로드 주소의 `expiresAt`은 서버 `Clock` + 10분, 서명 자체는 SDK가 실제 시각으로 한다 (테스트 시계로 서명하면 저장소가 이미 만료로 본다. 운영에서는 둘이 같다)
- 1: 검사 실패 `details.fields`의 키는 본문 칸 이름, 키 헤더는 `Idempotency-Key` (spec에 없음)
- 5: 본문 없는 PATCH(`required = false`)는 `{}`와 같이 아무것도 바꾸지 않고 200 (spec "pageNumber가 없으면"을 넓게 읽음)
- 2: 같은 키로 다시 오면 사진 상태와 상관없이(이미 올렸거나 `replaced`여도) 새 업로드 주소를 준다 (spec "같은 키"가 상태를 가르지 않음)
- 2: 업로드 주소에 서명된 임의 쿼리 값 `upload`를 넣는다. 같은 초에 다시 서명해도 주소가 달라야 해서(V5 "다른 uploadUrl"), 서명 시각은 실제 시각이라 테스트 시계로 바꿀 수 없다
- 1: `.env.example`에 `S3_ENDPOINT`·`S3_REGION`을 더하지 않았다. 고칠 수 있는 곳 밖이라 기본값(`http://localhost:${S3_PORT}`, `us-east-1`)으로 둔다

## Changes

- 6: 준비 고침 한 번. V19가 같은 사용자의 두 번째 세션을 열 때 같은 제목의 책을 더해 409 BOOK_DUPLICATE가 났다. 두 번째 세션은 다른 제목의 책으로 연다(도우미 `startWithNewBook(user, title)`를 더함)
- 7: 준비 고침 한 번. V30이 `@DirtiesContext`로 컨텍스트를 닫자 함께 쓰는 PostgreSQL 컨테이너 빈도 내려가 다른 테스트 114개가 연결 거부로 실패했다. 컨텍스트는 두고 테스트 뒤 그 컨텍스트의 예약 작업만 멈춘다(`ScheduledAnnotationBeanPostProcessor.destroy()`)

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 같은 키·같은 shotOrder 재전송이 유일 인덱스 위반으로 500 | Medium | kept | 단위 2(V5~V8, V15)가 처리한다. 이 층에서도 행은 늘지 않는다 | 단위 1 |
| 50장 상한 없음 | Medium | kept | 단위 2(V12~V14) | 단위 1 |
| `done` 세션에 사진이 붙어도 상태 그대로, `openSession.photoCount` 0 | Medium | kept | 단위 3(V9~V11, V26~V28) | 단위 1 |
| 서명한 Content-Length를 저장소가 지키는지 미확인 | Medium | kept | 단위 4 V2가 HEAD로 크기를 다시 본다 | 단위 1 |
| JSON 본문 크기 상한 없음(clientOcr 검사 전 전체를 읽음) | Low | kept | 서버 공통 설정의 일이다. 사진 등록만의 문제가 아니다 | 단위 1 |
| `StorageProperties.toString()`에 비밀 키 | Low | fixed | 비밀을 가리는 `toString` | 단위 1 |
| 같은 키 동시 재전송이 50번째 자리면 진 쪽이 409 PHOTO_LIMIT_REACHED | Medium | fixed | 한도 409일 때도 같은 키를 다시 보고 200 | 단위 2 |
| 같은 키 재전송이 올린·`replaced` 사진에도 PUT 주소를 줘 덮어쓰기·되살리기 가능 | Medium | kept | spec이 상태를 가르지 않는다. 자기 사진이고, 완료 통보는 `registered`만 받는다 | 단위 2 |
| 모든 무결성 위반을 같은 키 아니면 409 INVALID_STATE로 바꿈 | Low | kept | 지금 스키마에서 걸릴 제약은 유일 인덱스 둘뿐이다 | 단위 2 |
| 서명한 `upload` 쿼리를 실제 S3가 받는지 미확인 | Low | kept | SeaweedFS에서 V1 PUT으로 확인. S3도 서명된 임의 쿼리를 허용한다 | 단위 2 |
| 같은 키 동시 처리가 READ COMMITTED와 세션 잠금 순서에 기댐 | Medium | kept | V7이 10회 × 5로 확인. 격리 수준을 바꾸지 않는다 | 단위 2 |
| 만료 닫기 UPDATE와 동시 등록이 엇갈리는 테스트 없음 | Medium | kept | UPDATE가 행 잠금 뒤 `photo_count`를 다시 보고, 등록은 닫기 뒤 잠근다. 결과가 같다 | 단위 3 |
| V28이 `done` 분기에 거의 닿지 않음 | Medium | kept | 늦은 등록이 `reviewing`으로 돌리는 것이 spec(CAP-05)이라 그 분기는 원래 드물다. 끝+사진이 `done`이면 실패한다 | 단위 3 |
| `V7` 주석에 reviewing 없음 | Low | kept | 적용된 마이그레이션은 고치지 않는다 | 단위 3 |
| 저장소 오류·느림이 500, 시간 제한 없음 | Medium | fixed | SDK 호출 시간 제한(전체 10초, 시도 3초). 실패는 500이고 사진은 `registered` 그대로라 다시 부르면 이어진다 | 단위 4 |
| 완료 통보는 길이만 보고 내용은 안 봄(같은 길이 덮어쓰기) | Medium | kept | spec이 정한 확인(있음·크기)이다. 자기 사진만 바뀐다 | 단위 4 |
| `Sessions.publicIdOf`가 사용자 조건 없이 공개 ID를 줌 | Low | kept | 사진 행의 세션 ID에서만 부른다 | 단위 4 |
| PATCH 값 검사(422)가 주인 확인(404)보다 앞 | Medium | kept | 남의 사진의 있음은 드러나지 않는다(422는 본문만 본다). 등록도 같은 순서다 | 단위 5 |
| 동시 PATCH·PATCH와 uploaded 테스트 없음 | Medium | kept | 사진 행 잠금으로 줄 선다 | 단위 5 |
| 이상한 PATCH 본문(배열·소수·큰 수) 테스트 없음 | Medium | kept | 코드는 422로 막는다. 틀려도 쪽수가 잘못 바뀌지 않는다 | 단위 5 |
| 다시 찍기에서 요청 `shotOrder`가 범위 밖이면 422 | Low | fixed | spec "요청의 shotOrder는 쓰지 않는다"대로 다시 찍기면 검사하지 않는다 | 단위 6 |
| 다른 사용자의 사진 ID로 다시 찍기 테스트 없음 | Medium | kept | `findOwnedForUpdate`가 사용자로 거른다. V19는 같은 사용자의 다른 세션으로 같은 길을 본다 | 단위 6 |
| 다시 찍기 뒤 같은 키 재시도(INVALID_STATE → 200) 테스트 없음 | Medium | kept | 코드는 INVALID_STATE에서도 같은 키를 다시 본다. V5·V8과 같은 길 | 단위 6 |
| 워커가 임대 중인 사진을 다시 찍기 | Medium | kept | 작업 행을 지우면 워커의 쓰기가 0행이 된다(ADR 0011). 워커 폴더가 확인한다 | 단위 6 |
| 지운 뒤 이전 사진 주소로 늦게 올린 파일이 고아로 남음 | Low | kept | 용량 문제뿐이다. 주소는 10분이면 끝난다 | 단위 6 |
| 계속 실패하는 줄이 배치 앞을 막아 뒤 줄을 못 지움 | Low | fixed | 시도 횟수, ID 순으로 집는다 | 단위 7 |
| `work/README.md` 옛 폴더 줄과 폴더를 지우지 않음(spec "같이 고칠 문서"와 다름) | Medium | kept | 다른 작업 폴더를 고치면 `/ship` 검사 3이 막는다(Read first slice 줄). 줄 내용을 "모두 옮김, 사람이 지운다"로 바꿨다 | 단위 7 |
| `server/CLAUDE.md` 패키지 구조 | Low | kept | 확인했다. `photo/`·`job/` 설명이 아직 맞아 고치지 않는다(파일 지우기는 `photo` 안의 일) | 단위 7 |
| V29가 기본 5분 주기 작업과 겹치면 줄이 먼저 지워질 수 있음 | Low | kept | 삭제와 단언 사이 몇 ms다. REV-08 V16도 같다 | 단위 7 |
| 파일 지우기 작업이 트랜잭션 안에서 저장소를 부름(연결·행 잠금을 오래 쥠) | Medium | kept | spec Decisions가 받아들였다. SDK 시간 제한(전체 10초, 시도 3초)이 쥐는 시간을 묶는다 | 단위 7 |
| 책을 지운 뒤 아직 유효한 업로드 주소로 올린 파일이 고아로 남음 | Medium | kept | 주소는 10분이면 끝나고 용량 문제뿐이다 | 단위 7 |
| 지우기가 계속 실패해도 로그·지표가 없음 | Low | kept | `attempts`·`last_error`가 DB에 남는다 | 단위 7 |

## Not tested

- 1: V1은 같은 크기 PUT만 본다(틀린 크기 거절은 V2)
- 1: V3는 413일 때 사진 행·`photoCount`를 보지 않는다
- 2: V5는 시계를 1분 움직여 서명이 달라지므로 `upload` 쿼리 없이도 통과한다. 새 주소로 실제 PUT은 보지 않는다
- 2: 한도에 걸린 세션에 같은 키 재전송(순차·동시), 같은 키로 다른 세션 경로(422)는 보지 않는다
- 2: V8은 끝낸 뒤 세션 상태·사진 행을 보지 않는다
- 3: V27의 "다시 찍기는 세지 않음"은 단위 6이 생긴 뒤에도 따로 테스트하지 않는다(V13이 `photoCount`로 본다)
- 3: V28은 두 순서(끝 먼저·등록 먼저)가 모두 나오는지 보장하지 않는다
- 3: V11은 `endedAt`을 직접 보지 않는다
- 4: `registered`가 아니면 저장소를 부르지 않는 것, `run_after`·`uploaded_at` 값, 완료 통보와 다시 찍기의 경주는 보지 않는다
- 4: V2는 작은 쪽(`byteSize - 1`)만 보고, 저장소가 틀린 크기를 거절했는지는 보지 않는다
- 5: PATCH의 이상한 본문(객체·배열·소수·본문 없음·깨진 JSON), `registered` 밖 상태·끝난 세션에서 고치기, 동시 PATCH는 보지 않는다
- 6: 이전 사진이 `processing`(임대 중)인 경우, 새 사진 키가 `storage_deletions`에 들어가지 않는지, 끝난 세션에서 다시 찍기, 다른 사용자의 사진 ID, 다시 찍기의 같은 키 재전송은 보지 않는다
- 7: 저장소 실패와 재시도, 배치 한도, 여러 서버의 `SKIP LOCKED`, `processing` 작업 취소, 다시 찍기로 바뀐 사진(`replaced_by`)이 있는 책, 세션 여러 개·사진 없는 책 삭제는 보지 않는다
- 1: V4는 검사 실패 때 `photoCount`가 0인지 보지 않는다
