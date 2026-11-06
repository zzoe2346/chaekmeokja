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
- 1: `.env.example`에 `S3_ENDPOINT`·`S3_REGION`을 더하지 않았다. 고칠 수 있는 곳 밖이라 기본값(`http://localhost:${S3_PORT}`, `us-east-1`)으로 둔다

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 같은 키·같은 shotOrder 재전송이 유일 인덱스 위반으로 500 | Medium | kept | 단위 2(V5~V8, V15)가 처리한다. 이 층에서도 행은 늘지 않는다 | 단위 1 |
| 50장 상한 없음 | Medium | kept | 단위 2(V12~V14) | 단위 1 |
| `done` 세션에 사진이 붙어도 상태 그대로, `openSession.photoCount` 0 | Medium | kept | 단위 3(V9~V11, V26~V28) | 단위 1 |
| 서명한 Content-Length를 저장소가 지키는지 미확인 | Medium | kept | 단위 4 V2가 HEAD로 크기를 다시 본다 | 단위 1 |
| JSON 본문 크기 상한 없음(clientOcr 검사 전 전체를 읽음) | Low | kept | 서버 공통 설정의 일이다. 사진 등록만의 문제가 아니다 | 단위 1 |
| `StorageProperties.toString()`에 비밀 키 | Low | fixed | 비밀을 가리는 `toString` | 단위 1 |

## Not tested

- 1: V1은 같은 크기 PUT만 본다(틀린 크기 거절은 V2)
- 1: V3는 413일 때 사진 행·`photoCount`를 보지 않는다
- 1: V4는 검사 실패 때 `photoCount`가 0인지 보지 않는다
