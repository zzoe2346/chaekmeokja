# Report: 워커 기반, 작업 큐 가져가기와 결과 저장 뼈대

plan: [plan.md](plan.md) · Stack: #192~#197

Stopped: none
Reviewed: 2026-11-17

## Read first

- design: 임베딩 재시도 때 같은 문장에 기다리는 `queued` 작업이 있으면 재시도하지 않고 `done`으로 끝냄, 유니크 위반도 같게 (spec Decisions)
- design: Voyage 4xx(키 오류 포함)도 다른 실패처럼 재시도한 뒤 `failed` (spec Decisions)
- ship: 규칙과 다르게 처리한 것 2개. ① main rebase 충돌(`docs/dev/lessons.md` 표 끝 덧붙이기)을 멈추지 않고 두 쪽 줄을 모두 남겨 풂 ② 검사 2(테스트 커밋 뒤 테스트 고침)를 멈추지 않고 내가 ship에서 더한 층 끝 커밋 메시지를 `/build` 준비 고치기 꼴로 바꿈. 둘 다 Changes에 있음
- design: 외 2개는 spec Decisions(`last_error`·로그에 정해진 종류만, 큰 객체는 `HEAD` 크기로 `too_large`)

## Assumptions

- worker-run-loop: 분석 자식은 SIGINT를 무시함. 터미널의 Ctrl-C가 프로세스 묶음 전체로 가도 처리 중인 분석을 끝까지 하게 하려고 (spec "실행"에 신호 처리 대상이 부모만 적혀 있음)

- slice: 설계 PR #160이 이미 main에 머지돼, 문서 층 `work/2026-11-05-worker-foundation/docs`를 `origin/main`에서 새로 만들고 plan·report만 얹음. 원격의 같은 이름 브랜치는 머지 전 커밋이라 푸시할 때 `--force-with-lease`가 필요함 (squash 머지로 이력이 다름)
- slice: `worker-ci`가 실제 uv·Testcontainers로 도는지는 단위 1 PR에서 처음 확인함. 깨지면 그 층에서 고치고 Changes에 적음 (도구 PR #174는 `pyproject.toml`이 없어 테스트 잡을 건너뜀)
- slice: V20은 임대 값(앞 절)이 단위 1에서 이미 맞지만, 재시도 간격(뒤 절)이 처음 나오는 단위 3에 둠. 한 ID는 한 단위에만 둠
- slice: spec "같이 고칠 문서"는 모두 단위 1에서 고침. `worker/CLAUDE.md`의 "채택 전에는 짜지 않는다"가 단위 1의 큐 코드와 부딪히기 때문
- slice: 의존성은 spec `Dependencies:` 그대로 두되 쓰는 단위에서 더함(`boto3` 단위 2, `httpx` 단위 4)

## Changes

- slice: 원격의 옛 `work/2026-11-05-worker-foundation/docs` 브랜치는 #160 머지 때 이미 지워져 있어 강제 푸시 없이 올림(Assumptions의 `--force-with-lease`는 필요 없었음). 로컬 추적 정보만 `git fetch --prune`으로 정리
- worker-claim: 테스트 작성자가 쓰는 동안 같은 작업 트리에 구현 초안을 먼저 둬, 구현 전 실패는 초안을 치운 뒤 따로 돌려 봄(모듈 없음으로 모으기 실패, V25 실패). 테스트는 초안의 생성자 인자 수(`JobQueue(conninfo, settings)`)만 따름
- ship: 검사 1 CI worker-test 린트(`test_complete.py`·`test_storage.py` import 순서). 로컬 ruff 캐시가 오류를 가렸음. worker-analyze-complete 층 끝에 `test(worker): import 순서 준비 고침`으로 ruff `--fix`만 적용함. 판정 줄과 테스트 내용은 그대로. 처음 `style(` 커밋으로 올려 검사 2가 걸렸고, 층 끝의 내 커밋이라 메시지만 준비 고침 꼴로 바꿈
- ship: 0 main을 따라잡는 rebase에서 `docs/dev/lessons.md` 표 끝 충돌(iOS 스택 회고 줄과 이 폴더 회고 줄). 두 쪽 줄을 모두 남김. 판단할 내용이 없는 덧붙이기 충돌이라 멈추지 않음

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 설정 값 범위(음수 간격, 0초 제한 시간·쉬기, 0바이트 상한)가 시작 검사를 통과 | Low | fixed | 바쁜 반복·즉시 시간 초과를 막는 검사 한 줄씩이라 바로 고침. 변수 이름만 오류에 담음 | worker-claim |
| 가져간 사진을 상태 조건 없이 `processing`으로 덮어씀 | Medium | kept | 가져가는 작업은 `queued`·임대 끝난 `processing`뿐이고, 다시 찍기는 작업 행을 지워 가져가지 않음. 완료 쓰기의 시도 번호 조건(V7·V8)이 결과를 막음 | worker-claim |
| DB 연결이 깨진 뒤 다시 연결하는 길이 이 층에 테스트 없음 | Medium | kept | 실행 반복 층의 V24가 확인함 | worker-claim |
| `retry_delay(max_attempts)`가 `IndexError` | Low | kept | 실패 쓰기가 `attempts >= max`면 먼저 `failed`로 감. V11이 단위 3에서 확인 | worker-claim |
| 분석·저장소 예외, 제한 시간, 큰 객체, 결과 검사가 이 층에 없음 | Medium | kept | plan대로 단위 3(worker-analyze-failure)이 V10~V19·V26·V30·V31·V35로 닫음. 이 층만 머지되는 일은 없음(스택은 한꺼번에 머지) | worker-analyze-complete |
| `embed_highlight`를 가져가면 처리 없이 임대만 씀 | Medium | kept | 단위 4(worker-embed)가 닫음. 실행 반복(단위 5)이 그 뒤라 이 사이에 큐를 도는 프로세스가 없음 | worker-analyze-complete |
| 완료 쓰기가 0행이어도 같은 로그 | Low | fixed | 로그에 `written=` 칸을 더함 | worker-analyze-complete |
| `_PHOTO_READY`에 사진 상태 조건 없음 | Low | kept | 같은 트랜잭션의 작업 쓰기가 시도 번호로 먼저 막음. 결과가 같음 | worker-analyze-complete |
| 파이프 값을 풀지 못하면(UnpicklingError 등) 실패 쓰기 없이 예외 | Medium | fixed | `invalid_result`로 실패 쓰기 | worker-analyze-failure |
| 모양이 틀린 결과(순회 불가 sentences, 불리언 순위, 정수 아닌 묶음, NaN 신뢰도)가 예외 또는 통과 | Medium | fixed | 결과 검사가 예외 없이 거르고 `invalid_result`. spec 목록보다 넓힘 | worker-analyze-failure |
| 자식 예외 표시가 일반 문자열 `"error"` | Low | fixed | 따로 둔 형(`_ChildError`)으로 바꿈 | worker-analyze-failure |
| HEAD 응답에 크기가 없으면 KeyError | Low | fixed | `storage_error`로 바꿈 | worker-analyze-failure |
| `poll` 뒤 `recv`에 제한 시간 없음(자식이 반쯤 쓰고 멈춤) | Medium | kept | 자식은 한 번 보내고 끝나고, 죽으면 EOF로 풀림. 멈춘 채 살아 있는 경우만 남아 드묾 | worker-analyze-failure |
| V19가 GET이 없었는지 직접 보지 않음 | Medium | kept | 테스트 커밋 뒤라 판정 줄을 더할 수 없음. 구현은 HEAD로 먼저 거르고 GET도 상한+1까지만 읽음 | worker-analyze-failure |
| 완료·실패 쓰기의 DB 예외가 `process_one` 밖으로 나감 | Low | kept | 실행 반복(단위 5, V24)이 잡고 다시 연결. 작업은 임대가 끝나면 다시 가져감 | worker-analyze-failure |
| 사진 본문 읽기 전체 시간 상한 없음(소켓 읽기 제한만) | Low | kept | 천천히 흘려주는 저장소는 운영 S3·SeaweedFS에서 드묾. 임대 만료로 회복 | worker-analyze-failure |
| `httpx.InvalidURL` 등 `HTTPError`가 아닌 예외면 실패 쓰기 없이 작업이 남음 | Low | fixed | `embedding_error`로 바꿈 | worker-embed |
| Voyage 응답 전체 시간 상한 없음(단계별 제한만) | Low | kept | spec "HTTP 연결·읽기 제한 시간" 그대로. 임대 만료로 회복 | worker-embed |
| 재시도 0행의 두 까닭(기다리는 작업, 남의 시도)을 같은 길로 처리 | Low | kept | 남의 시도면 done 쓰기도 0행이라 False. 데이터가 같음 | worker-embed |
| 4xx도 최대 횟수까지 Voyage를 다시 부름 | Low | kept | spec Decisions(위험: 외부호출) 그대로. 4번으로 막힘 | worker-embed |
| 예상하지 못한 예외가 나면 반복이 끝나고 프로세스가 죽음 | Low | fixed | 형 이름만 남기고 쉬었다 다시. 작업은 임대 만료로 다시 가져감 | worker-run-loop |
| 완료·실패 쓰기 중 DB 오류는 V24(첫 연결 실패)가 확인하지 않음 | Medium | kept | 같은 `except` 갈래로 쉬었다 다시 가고, 연결은 `_transaction`이 버려 새로 맺음. 결과는 임대 만료 뒤 재처리로 같음 | worker-run-loop |
| 멈춤 검사와 가져가기 사이에 신호가 오면 하나 더 처리 | Low | kept | 처리 중인 작업은 끝까지 하므로 데이터가 상하지 않음 | worker-run-loop |
| DB가 계속 안 될 때 지수 백오프 없음 | Low | kept | `idle-sleep`(1초)마다 경고 한 줄. 운영 배포 때 다시 봄(spec Deferred 배포) | worker-run-loop |
| 분석 자식의 SIGINT 무시는 spec에 없고 테스트도 없음 | Low | kept | 터미널 Ctrl-C가 묶음 전체로 가 분석 자식이 먼저 죽는 것을 막음. 멈춤은 부모가 정함 | worker-run-loop |

## Not tested

- worker-claim: `locked_until = now()` 경계, `WORKER_MAX_ATTEMPTS`를 바꾼 가져가기 한계
- worker-claim: 다 쓴 작업 끝내기와 가져가기가 동시에 일어나는 경우(V3는 같은 작업을 다투는 경우만)
- worker-analyze-complete: `complete_analyze`의 반환값(0행이면 False), 문장 INSERT 중간 실패 때 옛 문장이 되돌아오는지(V9는 사진 UPDATE에만 주입)
- worker-analyze-complete: 분석기가 실제로 자식 프로세스에서 도는지(같은 프로세스여도 V16 통과), 기본 `EmptyAnalyzer` 경로
- worker-analyze-failure: V19의 "GET 요청 없음"(분석기가 안 불린 것과 대조로만 봄), 응답 없는 저장소(read timeout), 403·500 코드의 `storage_error`
- worker-analyze-failure: 풀 수 없는 파이프 값, 모양이 틀린 결과(고친 검사지만 테스트 없음)
- worker-embed: NOT EXISTS와 서버 INSERT의 경합은 V49의 트리거 한 경로로만, 응답 벡터에 NaN·불리언이 섞인 경우, 느리게 흘리는 응답
- worker-run-loop: 처리 중 연결 끊김과 연결 실패가 아닌 DB 오류 갈래, 로그 쪽의 비밀 값(출력만 봄), SIGINT와 묶음 전체 SIGTERM
- worker-claim: 가져갈 때 문장이 지워졌거나 문장 행이 없는 `ClaimedJob`(단위 4 V39가 처리 쪽에서 봄)
