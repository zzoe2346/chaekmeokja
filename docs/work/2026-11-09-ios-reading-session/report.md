# Report: 독서 세션 화면 (책 고르기, 독서 중, 촬영·업로드, 되짚어 보기)

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first
- design: 갈 곳 없는 사진(세션 없어짐, 마친 세션, 한도, 413·422)은 큐에서 지움 (spec Decisions, 위험: 작업유실)
- design: 큐의 같은 사진은 한 번에 한 단계만 돌아 PUT이 둘 뜨지 않게 함 (spec Decisions, 위험: 동시성)
- design: 외 4개는 spec Decisions (마치기 키, 사진 키 만드는 때, 다시 부르기 간격, 흐림 기준 칸)
- slice: 단위가 12개라 폴더를 둘(세션·촬영·업로드 / 되짚어 보기)로 나눴어야 했음. 그대로 진행

## Assumptions
- slice: 업로드 큐(단위 4·5)를 S05(단위 6) 앞에 둠 (S05 사진 수와 독서 끝 갈 곳이 큐를 봄)
- slice: V14(사진 수가 확정 즉시 늚)는 촬영이 생기는 단위 8에 둠 (확정이 처음 생기는 곳)
- slice: V41(바뀐 사진 캐시 지우기)은 단위 5에서 큐에 `replacesPhotoId`로 바로 넣어 확인함 (다시 찍기 화면은 단위 12)
- slice: V65(로그에 본문·서명 주소 없음)는 V29·V34·V58 시나리오가 모두 생기는 단위 11에 둠
- slice: V73(깨진 세션 json)은 마치기 키가 생기는 단위 11에 둠 (`nextShotOrder` 부분은 단위 6에서도 생기지만 한 줄은 한 단위에)

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |

## Not tested
