# Spec: Voyage 키가 없어도 워커가 사진을 분석한다 (WRK-11)

intent: [intent.md](intent.md) · previous: [`2026-11-05-worker-foundation`](../2026-11-05-worker-foundation/spec.md)
depends: none
roadmap: 워커 (로드맵 워커 절에는 번호가 없다. `queue_status`는 999로 본다)
linear: SEO-86

## Design

### 설정 (바뀜)

| 환경 변수 | 기본 | 뜻 |
| --- | --- | --- |
| `VOYAGE_API_KEY` | 없음(선택) | 임베딩(ADR 0025). 없거나 비면 임베딩을 끈다 |

- `Settings.voyage_api_key`는 빈 글이 될 수 있다. 다른 설정처럼 앞뒤 공백을 지운 뒤 비었으면 없음으로 본다(`"   "`도 없음). `Settings.embedding_enabled`는 키가 있을 때 참.
- 시작할 때 키가 없으면 로그(stderr)에 경고 한 줄 `embedding disabled reason=no_key`. 키 값은 남기지 않는다.
- 나머지 설정 검사(S3 키, 간격 개수, 제한 시간)는 그대로 종료 코드 2.

### 가져가기 (바뀜)

- 임베딩이 꺼져 있으면 가져가기 쿼리(`_CLAIM_ONE`)가 `job_type = 'analyze_photo'`만 본다. `embed_highlight`는 `queued`든 임대가 끝난 `processing`이든 손대지 않는다. `attempts`도 늘지 않는다.
- 임베딩이 켜져 있으면 지금과 같다(두 종류를 `run_after, id` 순으로 섞어 가져감).
- 횟수를 다 쓴 작업을 `failed`로 바꾸는 앞 단계도 꺼져 있으면 `analyze_photo`만 본다(꺼진 동안 임베딩 작업이 `failed`가 되지 않게).

## Decisions

- 키가 없으면 임베딩 작업을 가져가지 않고 남긴다. 버린 것: 가져가서 빈 결과로 끝내기(키를 넣어도 다시 만들지 않음), 가져가서 실패로 세기(4번 뒤 `failed`가 되어 다시 켜도 처리되지 않음).
- 쌓이는 `queued` 행은 문장 저장·수정마다 한 줄이라 작다. 상한은 두지 않는다 (위험: 자원소모, 묻지 않음).
- 키는 시작할 때만 읽는다. 바꾸면 워커를 다시 켠다 (서버 스위치 `ACTION_SUGGEST_ENABLED`와 같은 방식).
- 고칠 머지된 테스트: `worker/tests/test_main.py` "test_bad_config_exits_with_code_2"의 `VOYAGE_API_KEY` 없음 → 종료 코드 2 부분 (새 동작: V1). 그 부분만 뺀다. 나머지 판정은 그대로.
- worker-foundation spec "설정" 표의 `VOYAGE_API_KEY` 필수는 머지된 폴더라 고치지 않는다. 이 spec이 기준이다. `.env.example`의 "비어 있으면 워커가 시작하지 않는다" 주석은 고친다.
- Dependencies: none

## Verify

- V1 (WRK-11) `VOYAGE_API_KEY` 없음 → 워커 프로세스가 시작해 2초 안에 끝나지 않음(SIGTERM을 보내면 종료 코드 0), stderr에 `embedding disabled reason=no_key` / 대조: `S3_ACCESS_KEY` 없음 → 종료 코드 2 (지금도 맞음: S3 키는 필수)
- V2 (WRK-11) `VOYAGE_API_KEY=""`(빈 글)와 `"   "`(공백만) → 각각 V1과 같음 / 대조: 키 있음 → stderr에 `embedding disabled` 없음
- V3 (WRK-11) 임베딩 꺼짐, 큐에 `embed_highlight`(먼저 생김)와 `analyze_photo`(나중에 생김) → `analyze_photo`를 가져가 처리, `embed_highlight`는 `queued`, `attempts` 0, 가짜 Voyage 호출 0 / 대조: 임베딩 켜짐, 같은 큐 → `embed_highlight`를 먼저 가져감
- V4 (WRK-11) 임베딩 꺼짐, 큐에 `embed_highlight`만 → 가져갈 것 없음(False), 행 그대로
- V5 (WRK-11) 임베딩 꺼짐, 임대가 끝난 `processing` `embed_highlight`(`attempts` 4 = 최대) → `failed`로 바뀌지 않고 그대로 / 대조: 임베딩 켜짐 → `failed`
- V8 (WRK-11) 임베딩 꺼짐, 임대가 끝난 `processing` `embed_highlight`(`attempts` 1) → 가져가지 않음, status·`attempts` 그대로 / 대조: 켜짐 → 가져가서 `attempts` 2
- V6 (WRK-11) 꺼진 채 남은 `embed_highlight`를 두고 키를 넣어 새 워커를 만듦 → 가져가 처리, 문장에 `embedding` 저장
- V7 (WRK-11) 임베딩 꺼짐, 출력·로그 어디에도 다른 비밀 값(`S3_SECRET_KEY`)이 없음 (지금도 맞음: 설정 값은 남기지 않음)

## Deferred

- 키를 다시 켜지 않고도 바꾸기(실행 중 다시 읽기).
- 오래 쌓인 `queued` 임베딩 작업 정리.
