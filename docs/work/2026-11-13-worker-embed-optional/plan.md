# Plan: Voyage 키가 없어도 워커가 사진을 분석한다 (WRK-11)

intent: [intent.md](intent.md) · spec: [spec.md](spec.md)

## Current state
- `Settings.from_env`가 `VOYAGE_API_KEY`를 필수로 읽어, 없으면 `ConfigError` → 종료 코드 2. `JobQueue`의 `_EXPIRE_EXHAUSTED`·`_CLAIM_ONE`이 `analyze_photo`·`embed_highlight`를 함께 본다.
- 먼저 머지: 고칠 머지된 테스트 `worker/tests/test_main.py` (#345)

## Shape
- `Settings.voyage_api_key: str`(빈 글 가능), `Settings.embedding_enabled: bool`(property)
- `JobQueue`: 임베딩이 꺼져 있으면 가져가기와 횟수 다 쓴 작업 끝내기가 `job_type = 'analyze_photo'`만 본다(쿼리 인자 `job_types`)
- `__main__`: 시작할 때 꺼져 있으면 `log.warning("embedding disabled reason=no_key")`

## Verify
- 전체: `cd worker && uv run ruff check . && uv run ruff format --check . && uv run pytest`
- 단위별: `uv run pytest tests/test_main.py tests/test_claim.py tests/test_embed.py`

## Units

### 1. 키 없이 시작하고 임베딩 작업은 남김
- Branch: embed-optional
- Depends on: none
- Done when: WRK-11
- Tests: V1, V2, V3, V4, V5, V6, V7, V8
- Touches: worker 설정, 작업 큐, 실행
- Risk: 작업유실, 자원소모
- Size: S

## App-only
none

## Rejected
- 키가 없을 때 `Embedder`가 빈 결과로 끝내기: 키를 넣어도 다시 만들지 않는다(spec Decisions).

## Deferred
- spec Deferred와 같음.
