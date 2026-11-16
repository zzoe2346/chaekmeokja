# Report: Voyage 키가 없어도 워커가 사진을 분석한다 (WRK-11)

plan: [plan.md](plan.md) · Stack: #346~#347

Stopped: none
Reviewed: none

## Read first
- design: 키가 없는 동안 queued 임베딩 작업에 상한을 두지 않음 (위험: 자원소모, 묻지 않음, spec Decisions)

## Assumptions
- slice: 시작 경고는 `__main__`에서 한 번만 남김 (`Settings`는 로그를 쓰지 않는 값 객체로 둠)

## Changes
- embed-optional: `.env.example`의 `VOYAGE_API_KEY` 주석을 고침 (spec Decisions)
- ship: main 위로 다시 올린 뒤 CI에서 V7(`test_disabled_worker_does_not_print_secrets`)이 한 번 -15로 끝남(2초 안에 SIGTERM 처리기를 걸지 못한 것으로 추측). 같은 커밋 재실행은 100개 통과. 결과를 새로 받으려고 이 줄로 CI를 다시 돌림

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 작업유실: 꺼진 동안 임대가 끝난 `processing` 임베딩 작업이 그대로 남음 | Medium | kept | 다시 켜면 기존 가져가기의 임대 만료 분기가 다시 가져감(V8 대조). 꺼진 동안은 손대지 않는 것이 spec 의도 | embed-optional |
| 외부호출: 빈 키로 Voyage를 부르는가 | Low | kept | 꺼지면 임베딩 작업을 가져가지 않아 `Embedder`가 불리지 않음(V3 Voyage 호출 0) | embed-optional |
| 데이터노출: 시작 경고에 비밀 값 | Low | kept | 고정 문구만 남김(V7) | embed-optional |

## Not tested
- embed-optional: V1·V2의 "2초 안에 끝나지 않음"은 시간 기준이라 시작 직후 죽는 경우만 잡음
- embed-optional: 켜진 워커와 꺼진 워커를 한 DB에서 동시에 돌리는 경우
- embed-optional: 꺼진 동안 임대 중(`locked_until`이 미래)인 `processing` 임베딩 작업
