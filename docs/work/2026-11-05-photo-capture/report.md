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

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |

## Not tested
