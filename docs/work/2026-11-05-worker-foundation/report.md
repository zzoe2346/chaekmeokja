# Report: 워커 기반, 작업 큐 가져가기와 결과 저장 뼈대

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first

- design: 임베딩 재시도 때 같은 문장에 기다리는 `queued` 작업이 있으면 재시도하지 않고 `done`으로 끝냄, 유니크 위반도 같게 (spec Decisions)
- design: Voyage 4xx(키 오류 포함)도 다른 실패처럼 재시도한 뒤 `failed` (spec Decisions)
- design: 외 2개는 spec Decisions(`last_error`·로그에 정해진 종류만, 큰 객체는 `HEAD` 크기로 `too_large`)

## Assumptions

- slice: 설계 PR #160이 이미 main에 머지돼, 문서 층 `work/2026-11-05-worker-foundation/docs`를 `origin/main`에서 새로 만들고 plan·report만 얹음. 원격의 같은 이름 브랜치는 머지 전 커밋이라 푸시할 때 `--force-with-lease`가 필요함 (squash 머지로 이력이 다름)
- slice: `worker-ci`가 실제 uv·Testcontainers로 도는지는 단위 1 PR에서 처음 확인함. 깨지면 그 층에서 고치고 Changes에 적음 (도구 PR #174는 `pyproject.toml`이 없어 테스트 잡을 건너뜀)
- slice: V20은 임대 값(앞 절)이 단위 1에서 이미 맞지만, 재시도 간격(뒤 절)이 처음 나오는 단위 3에 둠. 한 ID는 한 단위에만 둠
- slice: spec "같이 고칠 문서"는 모두 단위 1에서 고침. `worker/CLAUDE.md`의 "채택 전에는 짜지 않는다"가 단위 1의 큐 코드와 부딪히기 때문
- slice: 의존성은 spec `Dependencies:` 그대로 두되 쓰는 단위에서 더함(`boto3` 단위 2, `httpx` 단위 4)

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |

## Not tested
