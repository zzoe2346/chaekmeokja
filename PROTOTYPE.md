# 시제품: 울림 장 긴 문장과 감상 쓰기 모드

적용하지 않고 보관해 둔 시제품 브랜치. main에 머지하지 않는다.

- 만든 날: 2026-12-05
- 바탕: `feat/feeling-memo-no-life-card`(PR #555)의 `5d2f847a` 위
- 계기: TestFlight 2.1.0 (2)에서 긴 문장(4줄)일 때 쓰기 모드의 감상 칸이 아래 막대 뒤로 밀려 잘려 보임

## 바꾼 것

| 항목 | 전 | 시제품 |
| --- | --- | --- |
| 평소 문장 크기 | 항상 29pt | 문장이 장 높이 40% 안에 드는 첫 크기: 29 → 24 → 20pt |
| 쓰기 모드 문장 | 큰 글씨 그대로 | 20pt 3줄, 넘치면 "…" |
| 쓰기 모드 아래 막대 | 높이를 그대로 차지 | 통째로 접음 |
| "완료" | 막대 가운데 | 감상 칸 위 오른쪽 |
| 칸을 가로지르는 띠 | 보임 | 쓰기 모드에서 끔 |

- 토큰: `SentenceStyle.stageCompact`(24), `stageSmall`(20)
- 코드: `FeelingStepView.swift`(`fittedSentenceStyle`, `sentenceMeasures`, `bottomButtons`)

## 보는 법

- 개발 도구 → "울림 장 문장 길이"에서 길이 고르기 → "열기 (인생문장에 놓음, 감상 칸 보임)"
- 시뮬레이터: `-screen feelingStep -state lifeMoment -feelingLength mixed` (`short` `medium` `long` `veryLong`도 됨)

## 정하지 않은 것

- "건너뛰기" 초록 글자 버튼이 울림 장 바탕 위에서 대비 1.46:1로 거의 안 보임. 안: 위 "1 / 3" 줄 오른쪽으로 옮기기, 유리 캡슐, 색만 바꾸기
- "다음 문장" 위 가로 띠는 `safeAreaBar`의 스크롤 가장자리 효과. 안: 장이 넘칠 때만 켜기(`scrollEdgeEffectHidden(isWriting || !overflows, for: .bottom)`)
- 쓰기 모드 "완료"를 본문에 `dsText`로 둔 것은 디자인 시스템 규칙("아래 막대와 띠 안에서만") 밖
- 쓰기 모드에서 문장과 "완료" 사이 빈자리가 큼

## 하지 않은 것

- 전체 테스트, 프레임 QA, 새 테스트
