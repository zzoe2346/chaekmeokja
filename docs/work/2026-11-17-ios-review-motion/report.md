# Report: 되짚어 보기 문장 고르기·나누기·잇기 움직임

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
Reviewed: none

## Read first

## Assumptions

- slice: 단위 2는 단위 1 위에 쌓는다 (V9의 C안 체크가 단위 1의 `DSCheckMark`에 기댄다)
- slice: V9, V11, V12는 main에서도 이미 맞는 줄이 섞여 있어 단위 2·1의 구현 전 실패를 기대하지 않는다 (spec "지금도 맞음"과 같은 처리)

## Changes

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 체크 안에 애니메이션이 없어 부모가 애니메이션을 걸지 않는 화면(해보기 목록, 동의)에서는 곧바로 바뀜 | Low | kept | 이전 `contentTransition`도 같은 조건이라 퇴행이 아님. 화면마다 타이밍을 정하는 것은 부모 몫 | 1 |
| 공개 `symbol`·`color`와 `body`가 그리는 값이 따로 있음 | Low | kept | 지금은 같은 상수를 씀. 한쪽만 고칠 위험은 작음 | 1 |
| 빈 원 위에 채운 체크를 겹쳐 가장자리에 옅은 테가 보일 수 있음 | Low | kept | 두 기호 크기가 같아 가려짐. 단위 2 녹화로 눈 확인 | 1 |
| 새 소스 검사 파일이 테스트 타깃에 드는지 | Low | kept | 동기화 폴더라 자동으로 듦. 앱 테스트 수가 530에서 546으로 늘어 확인함 | 1 |

## Not tested

- 1: V11, V12는 구현 전에도 통과한다 (spec "지금도 맞음": 공개 값과 다른 화면은 이미 그대로). 구현 전 실패는 V16의 컴파일 실패와 V10
- 1: `body`가 `scale`·`opacity` 값을 실제로 쓰는지. `scaleEffect(1)`로 고정해도 V10·V16은 통과한다
- 1: 동작 줄이기 환경값이 `scale`에 전달되는지, 실제 움직임과 잔상(단위 2 녹화로 봄)
