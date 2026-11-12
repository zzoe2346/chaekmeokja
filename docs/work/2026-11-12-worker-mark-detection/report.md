# Report: 실제 사진에서 형광펜·밑줄 문장을 놓치지 않는 표시 판정 (WRK-10)

plan: [plan.md](plan.md) · Stack: #<첫 PR>~#<마지막 PR>

Stopped: none
<!-- 스킬이 멈추면 `<스킬>: <이유>`로 바꾼다(예: `ship: PR #82 검사 2`). /queue가 이 줄을 보고 다시 꺼내지 않는다. 이어 가면 none으로 -->
Reviewed: none
<!-- 몰아 보기에서 사람이 보면 날짜로 바꾼다(docs/work/README.md "몰아 보기") -->

## Read first
- design: 종이 밝기 닫기가 사진마다 한 번 더 돈다. 측정상 한 장에 수십 ms (spec Decisions, 위험: 자원소모, 묻지 않음)
- design: 실제 시험 사진 13장(약 6.4MB)을 Git LFS 없이 커밋하고 루트 CLAUDE.md 사진 규칙에 예외를 둔다 (spec Decisions)
<!-- 사람이 뒤집을 만한 것만, 다섯 줄까지(실패한 채 올린 것, spec과 부딪힌 것은 이 수에 넣지 않는다): spec Decisions의 (위험: …, 묻지 않음)·(코드 모양)·(바꾸기) 결정(/slice가 세 줄까지 옮긴다), 앱이 보는 동작이 spec과 달라진 것, kept한 위험 중 큰 것, 실패한 채 올린 것, spec·마이그레이션을 바꿔야 할 것 같은 것, 폴더를 나눴어야 했던 것 -->

## Assumptions
- slice: 단위 하나로 둔다. 회귀 자료·문서를 나누면 뒤 단위 Verify가 구현 전에도 통과한다 (plan Rejected)
- slice: 시험 사진·기기 OCR은 앞 세션 scratchpad의 `ocrdbg/p<n>.jpg`·`p<n>.dev.json`을 쓴다. 설계 세션의 비교 스크립트가 읽은 파일과 같다
<!-- spec에 답이 없어 정한 것. 위험에 걸리면 끝에 (위험: <이름>) -->

## Changes
- mark-detection: 머지된 `test_analysis.py` ANL-06 V1(맥 전용)의 합성 밑줄을 "있다." 끝까지로 줄였다(준비 고침). 선이 "그래서 시작은" 아래까지 그어져 있어 새 몫 0.4에서 그 문장도 밑줄이 됐다. spec은 이 테스트를 고칠 머지된 테스트로 보지 않았다(CI Linux에서는 건너뛰는 테스트)
- mark-detection: `worker/CLAUDE.md` "아직 정하지 않은 것"에서 영역→문장 규칙을 뺐다(open-questions와 맞춤, Touches 밖)
<!-- plan과 달라진 것. Touches 밖을 고친 것 포함 -->

## Risk decisions
<!-- 리뷰 지적과 Verify 밖 위험. 고친 것까지 전부 -->

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 종이 밝기 닫기가 큰 사진에서 float32 배열을 더 잡음(자원소모) | Low | kept | 앱이 긴 변 2048로 올리고 커널이 크기에 비례한다. 13장 판정 전체 약 0.5초 | #mark-detection |
| 두 종류가 같은 글자 수면 `highlighter`를 고름 | Low | kept | 옛 규칙과 같은 `max` 동작. 13장에 동률 없음 | #mark-detection |
| 세로 5px 팽창의 가짜 밑줄(굵은 글꼴·좁은 자간) | Low | kept | spec Deferred. 오검출 사진이 생기면 회귀 자료에 더한다 | #mark-detection |
| 쪽을 가로지르는 그림자 경계가 잉크로 잡힘 | Low | kept | spec Deferred. 13장 잘못 잡음 0 | #mark-detection |
| spec이 놓친 머지된 테스트 ANL-06 V1(맥 전용) | Low | fixed | 합성 밑줄 끝을 한 문장 아래로 줄이는 준비 고침 | #mark-detection |
| 표시 글자 0인 문장을 `chars and`로 막음(spec 밖 방어) | Low | kept | 몫 0 설정에서 빈 표시를 막는다. 기본값에서는 결과가 같다 | #mark-detection |
<!-- Severity: 리뷰 등급 High·Medium·Low. High를 kept로 두면 /ship이 멈춘다 -->

## Not tested
- mark-detection: V3의 하나씩 끈 대조는 찾은 수만 본다. 그때의 잘못 잡음 0은 확인하지 않는다
- mark-detection: 종이 밝기 커널 크기(짧은 변 4%, 최소 31px)는 합성 장면으로 지켜지지 않는다. 실제 13장 회귀만 지킨다
- mark-detection: experiments.md의 "색상 24~28, 최소 글자 12~16에서 결과 같음"과 처리 시간 수십 ms는 테스트가 없다
- mark-detection: ANL-06 V1(맥 전용)은 CI Linux에서 건너뛴다. 이 Mac에서만 돌려 통과를 봤다
- mark-detection: V14는 구현 전에도 통과한다. 색 펜 조건을 지키는지 보는 대조라 옛 코드도 빨간 선은 잉크, 회색 196은 옛 기준 110보다 밝아 표시 아님. 구현이 색 펜 조건을 빼면 실패한다
<!-- 테스트가 확인하지 않는 것(틀려도 통과할 것). 리뷰 ①에서 -->
