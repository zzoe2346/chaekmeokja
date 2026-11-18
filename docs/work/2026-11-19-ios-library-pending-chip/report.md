# Report: 서재 이어서 하기 칩을 할 일 문구로

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first

- pending-chip-copy: 큰 글자(AX)에서 "마치기만 남음" 칩이 한 줄로 끝나는지 자동 테스트가 없다. 시뮬레이터 접근성 글자에서 사람이 볼 것 (spec Deferred)

## Assumptions

- slice: V4(해보기 칩 그대로)는 구현 전에도 통과한다. 단위 1에 두고 Not tested로 옮긴다 (spec V4 "지금도 맞음")

## Changes

- pending-chip-copy: 고칠 머지된 테스트 "LIB-01 V20"은 스택보다 먼저 폴더 없는 PR #446으로 머지함(되짚어 보기 칩 판정 한 줄을 뺌, 사람이 "머지해")

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| `remainingPhotoCount` nil도 "마치기만 남음"으로 묶음 | Low | kept | spec Decisions대로. 서버가 review에 늘 int를 보내 nil은 생기지 않음 | pending-chip-copy |
| V5가 `LibraryModelTests.swift`가 없으면 읽기에서 던져 원인을 알아보기 어려움 | Low | kept | 지금 파일이 있고 결과가 같음 | pending-chip-copy |
| V5가 "장 보기"·"마치기만 남음"을 정확히 1번 세어 문구를 상수로 빼면 깨짐 | Low | kept | spec V5 그대로. 바꾸면 그때 새 폴더에서 고침 | pending-chip-copy |
| V6이 줄 위치와 개수만 셈 | Low | kept | 링크·칸 모양은 리뷰로 봄 | pending-chip-copy |
| 큰 글자에서 칩 한 줄 | Low | kept | spec Deferred, Read first에 사람이 볼 것으로 올림 | pending-chip-copy |

## Not tested

- pending-chip-copy: V4는 구현 전에도 통과함(해보기 칩은 바꾸지 않음, spec "지금도 맞음")
- pending-chip-copy: 칩이 `LibraryView.pendingRow`에서 `chipText` 결과로 그려지는지는 이 층 테스트가 보지 않음(IOS-24 V7 `StatusChipSourceTests`가 소스에서 셈)
- pending-chip-copy: `.unknown` 종류의 빈 칩 문구
- pending-chip-copy: `screens.md` 새 줄의 시안 링크와 칸 모양
- pending-chip-copy: 큰 글자에서 칩이 한 줄로 끝나는지
