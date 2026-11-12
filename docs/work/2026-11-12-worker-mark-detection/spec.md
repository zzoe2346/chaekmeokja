# Spec: 실제 사진에서 형광펜·밑줄 문장을 놓치지 않는 표시 판정 (WRK-10)

intent: [intent.md](intent.md) · previous: [`2026-11-11-worker-device-ocr`](../2026-11-11-worker-device-ocr/spec.md)(기본 분석기 RuleFirst, `client_ocr`로 문장 나누기)
depends: none
roadmap: 워커 (로드맵 워커 절에는 번호가 없다. `queue_status`는 999로 본다)
linear: SEO-19

## Design

### 판정 흐름 (`worker/src/chaekmeokja_worker/analysis/marks.py`)

```
사진 RGB ─┬─ 형광펜 마스크: HSV 색 범위(색상 hue_min~hue_max, 채도 saturation_min 이상) → 닫기 → 열기   (색상 최솟값만 바뀜)
          └─ 밑줄 마스크:
               1. 종이 밝기 = V 채널을 정사각 커널로 닫기(커널 = 짧은 변의 4%, 최소 31px, 홀수)
               2. 잉크 = (V ÷ 종이 밝기 ≤ ink_ratio_max) 또는 색 펜 조건(지금 그대로)
               3. 잉크를 세로로 underline_vertical_join px 팽창 (물결 손 밑줄 잇기)
               4. 긴 가로 커널로 열기(지금 그대로, 폭의 4%, 최소 15px) → 세로 3px 팽창(지금 그대로)
단어 판정: 지금 그대로(형광펜은 상자 면적, 밑줄은 단어 아래 띠의 열), 기준 word_coverage
문장 판정: 종류마다 표시 단어 글자 수를 세고, 많은 쪽 종류의 글자 수 c가
           c ÷ 문장 글자 수 ≥ sentence_share  또는  c ≥ sentence_min_chars 이면 그 종류의 표시 문장
```

- 바뀌는 것은 밑줄 잉크(1·2), 세로 이어 붙이기(3), 문장의 최소 글자 기준, 기본값 넷이다.
- 표시는 문장 단위로 저장한다. 문장의 일부(인용구 등)만 그어도 그 문장 하나 전체가 표시 문장이다(지금 `page_sentences` 행 그대로, intent 답). 이어진 표시 문장의 묶음(`mark_group`)은 지금 규칙 그대로다.
- `detect`, `build_masks`, `word_marks`, `sentence_marks`의 이름과 인자는 그대로 둔다. 분석기(`analyzers.py`)는 고치지 않는다.

### 설정 (`MarkSettings`, 환경 변수)

| 환경 변수 | 지금 | 새 기본 | 뜻 |
| --- | --- | --- | --- |
| `WORKER_MARK_HUE_MIN` | 22 | 26 | 형광펜 색상 최솟값(OpenCV 0~179) |
| `WORKER_MARK_WORD_COVERAGE` | 0.5 | 0.4 | 단어가 표시로 덮인 몫 |
| `WORKER_MARK_SENTENCE_SHARE` | 0.5 | 0.4 | 문장에서 표시 단어 글자의 몫 |
| `WORKER_MARK_INK_RATIO_MAX` | 없음 | 0.75 | 종이 밝기 대비 이보다 어두우면 잉크(새) |
| `WORKER_MARK_UNDERLINE_VERTICAL_JOIN` | 없음 | 5 | 가로 열기 전 세로 팽창 px. 1이면 팽창 없음(새) |
| `WORKER_MARK_SENTENCE_MIN_CHARS` | 없음 | 16 | 몫을 못 넘어도 표시 단어 글자가 이 수 이상이면 표시 문장. 0이면 끔(새) |
| `WORKER_MARK_INK_VALUE_MAX` | 110 | 지움 | 고정 밝기 잉크 기준. `INK_RATIO_MAX`로 바뀜 |

- `HUE_MAX`(58), `SATURATION_MIN`(42), `PEN_SATURATION_MIN`(90)은 그대로다.
- `.env.example`의 RuleFirst 값 절을 새 기본으로 고치고 새 변수 셋을 더한다.

### 시험 사진 (회귀 자료)

```
worker/tests/fixtures/marks/
├── p61.jpg … p74.jpg     사진 13장(61, 63~74). 앱이 올린 JPEG 그대로(긴 변 2048)
├── p61.ocr.json …        그 사진의 기기 OCR(clientOcr version 1) 그대로
└── answers.json          { "<사진 번호>": { "<문장 idx>": "highlighter" | "underline" } }
```

- 정답(문장 idx는 `sentences.split` 순서): 61{1,2,3 밑줄} 63{8,9 형광펜} 64{1,2,3 밑줄} 65{8,9 형광펜} 66{1,2,3 밑줄} 67{8,9 형광펜} 68{1,2,3 밑줄} 69{} 70{} 71{3 밑줄} 72{7,8 형광펜} 73{1 밑줄} 74{2,3,4,5 형광펜}. 합 26문장.
- 테스트는 분석기와 같은 길로 문장을 만든다: `Page.from_bytes` → `client_ocr.parse` → `sentences.split` → `marks.detect`. LLM과 DB는 쓰지 않는다.
- 사진 합계 약 6.7MB, 기기 OCR 합계 약 130KB.

### 문서

- 루트 `CLAUDE.md` "어디서나 지키는 것"의 사진 줄: "실제 사용자 사진을 커밋하지 않는다. 예외: `worker/tests/fixtures/marks/`의 시험 사진(저장소 주인이 찍은 것)".
- `docs/dev/experiments.md`: "표시 판정 개선 (WRK-10)" 절. 바꾼 규칙·값, 13장 결과(옛 값 13/26, 새 값 26/26 잘못 잡음 0, V3의 하나씩 끈 결과), 색상 최솟값 24~28·최소 글자 12~16에서 결과가 같았다는 것.
- `docs/open-questions.md` "워커 처리 규칙"의 "칠해진 영역을 문장으로 바꾸는 규칙"을 지우고 이 폴더를 가리킨다. `docs/dev/roadmap.md` 워커 절의 같은 줄을 이 폴더로 바꾼다.
- `marks.py` 머리말 주석을 새 흐름으로 고친다.

## Decisions

- 시험 분석기(저장소 밖 `relink.py`)의 규칙을 `marks.py`에 옮긴다. 시험 분석기는 기존 함수를 덮어썼지만, 여기서는 `build_masks`와 `sentence_marks` 안에서 바로 계산한다 (덮어쓰기는 읽기 어렵다)
- 잉크 = 상대 어두움 **또는** 지금의 색 펜 조건. 시험 분석기는 색 펜 조건을 뺐지만 Out of scope가 색 펜 판정을 그대로 두라고 한다. 이 spec을 쓰며 두 경우를 13장에 돌려 보니 모두 26/26, 잘못 잡음 0이었다 (색 펜 밑줄을 잃지 않음)
- 문장 종류 고르기는 "글자 수가 많은 종류 하나"로 한다. 시험 분석기는 몫으로 못 넘은 문장에 밑줄 → 형광펜 순서로 최소 글자를 봤다. 13장 결과는 둘 다 같았고(위와 같이 확인), 한 규칙이 읽기 쉽다
- `WORKER_MARK_INK_VALUE_MAX`를 지운다. 상대 비율이 대신하고, 두 기준을 같이 두면 어느 값이 판정을 정했는지 알기 어렵다. `.env.example`에 없던 변수라 설정 파일을 고칠 곳이 없다
- 사진은 저장소에 그대로 커밋한다(Git LFS 없음). 6.7MB 한 번이고, LFS는 새 도구·CI 설정이 필요하다 (intent Q1)
- 정답에 표시 종류까지 넣는다. 사진 61·74를 눈으로 보아 밑줄·형광펜이 정답 종류와 맞음을 확인했다. 종류가 틀리면 앱에 다른 표시로 보인다
- 회귀 테스트는 보통 `uv run pytest`에 넣는다(Linux CI에서 돈다). DB·Vision·글꼴을 쓰지 않아 플랫폼 차이가 없다. 13장 판정에 이 spec을 쓰며 잰 시간은 약 0.2초다 (intent Q3)
- 처리 시간: 종이 밝기 닫기(2048px에서 커널 약 53~61px)가 사진마다 한 번 더 돈다. 위 측정으로 사진 한 장에 수십 ms 안쪽이라 작업 제한 시간(P-JOB-02)에 영향이 없다 (위험: 자원소모, 묻지 않음)
- 세로 팽창의 가짜 밑줄(글자끼리 붙은 줄의 가로획이 이어짐) 대조군은 표시 없는 실제 사진 69·70과 13장의 표시 없는 문장 전부로 둔다. 합성 한글 글자 줄은 Linux CI에 한글 글꼴이 없어 만들 수 없다(`tests/support/client_ocr.py`는 기본 글꼴로 대신한다)
- 기능 ID는 새 `WRK-10`, Linear는 SEO-19 (intent Q5)
- 고칠 머지된 테스트: 없음. `ANL-03 V1`의 합성 노랑 (250,235,90)은 OpenCV 색상 27로 새 최솟값 26 안이고, 갈색 펜 밑줄은 V 160 ÷ 종이 245 = 0.65로 잉크다. `ANL-03 V2`(`sentence_share=0.9`)의 문장 0은 표시 글자 6자로 최소 글자 16에 못 미쳐 그대로 표시가 아니다. `test_client_ocr.py`·`test_default_analyzer.py`의 합성 쪽(노랑 칠, 파란 5px 선)도 같은 이유로 그대로다
- Dependencies: none

<!-- 읽음: worker/CLAUDE.md, analysis/marks.py, analysis/analyzers.py (판정 경로), tests/test_analysis.py·tests/support/client_ocr.py (머지된 판정 테스트와 합성 자료), docs/work/2026-11-11-worker-device-ocr spec·report, docs/dev/experiments.md, docs/dev/risk.md, docs/dev/testing.md "Worker and iOS", scripts/ship_check.py (고칠 수 있는 곳), docs/open-questions.md, .env.example -->

## Verify

- V1 (WRK-10) 시험 사진 13장을 새 기본값으로 판정 → 사진마다 표시 문장 idx와 종류가 `answers.json`과 똑같음. 모두 합해 26문장, 정답 밖 표시 0
- V2 (WRK-10) 표시 없는 사진 69·70 → 표시 문장 0개 / 같은 테스트 안의 대조로 사진 61 → 표시 문장 3개(표시 0이 판정이 꺼져서가 아님을 보임)
- V3 (WRK-10) 바꾼 것마다 끈 대조(13장, 다른 값은 새 기본) → `underline_vertical_join=1`이면 찾은 수 25 / `sentence_min_chars=0`이면 25 / `hue_min=22`이면 잘못 잡음 1(사진 70 문장 14, `highlighter`) / `word_coverage=0.5, sentence_share=0.5, hue_min=22, underline_vertical_join=1, sentence_min_chars=0`이면 13. 숫자는 이 spec을 쓰며 잰 값이다. 각 변경이 실제로 결과를 바꿨음을 보임
- V4 (WRK-10) 어두운 종이(V 190) 위 회색 가로선(V 130, 굵기 4px)이 단어 셋 아래에 있음 → 그 문장이 `underline` / 같은 장면에 선이 V 160(비율 0.84)이면 → 표시 아님
- V14 (WRK-10) 종이(V 245) 위 단어 셋 아래에 빨간 펜 선 RGB (196,60,60)(V 196, 비율 0.8, 채도 약 177, 색상 0) → `underline`(색 펜 조건) / 같은 자리에 회색 선 (196,196,196)(비율 0.8, 채도 0) → 표시 아님
- V5 (WRK-10) 4px 굵기 선이 가로 커널 길이보다 짧은 구간마다 4px씩 오르내리는 물결 밑줄 → 기본값에서 `underline` / `underline_vertical_join=1`이면 → 표시 아님
- V6 (WRK-10) 글자 50자 문장에서 표시 단어 16자 → 표시 문장(몫 0.32) / 15자 → 표시 아님 / `sentence_min_chars=0`이고 16자 → 표시 아님
- V7 (WRK-10) 글자 10자 문장에서 표시 단어 4자 → 표시 문장 / 3자 → 표시 아님 (기본 `sentence_share` 0.4)
- V8 (WRK-10) 단어 상자의 45%를 형광펜 노랑으로 칠함 → 그 단어 `highlighter` / 35% → 아님 (기본 `word_coverage` 0.4)
- V9 (WRK-10) OpenCV 색상 27인 노랑(채도 160 이상)으로 칠함 → `highlighter` / 색상 25 → 아님 (기본 `hue_min` 26)
- V10 (WRK-10) 한 문장에 형광펜 단어 10자, 밑줄 단어 6자(문장 20자) → `highlighter` 하나 / 같은 문장에 형광펜 6자, 밑줄 10자 → `underline` 하나
- V11 (WRK-10) `MarkSettings.from_env({})` → `hue_min=26, word_coverage=0.4, sentence_share=0.4, ink_ratio_max=0.75, underline_vertical_join=5, sentence_min_chars=16`, `ink_value_max` 칸 없음 / 여섯 환경 변수에 다른 값을 주면 → 그 값들
- V12 (WRK-10) 시험 사진 74와 기기 OCR로 `analyze_photo` 작업을 끝까지 처리(Linux 흉내, LLM 없음) → `page_sentences`에서 idx 2~5 행만 `mark_type=highlighter`, `mark_detected_by=opencv`, 넷이 같은 `mark_group`. 작업은 `done`
- V13 (WRK-10) 문서 검사(워커 테스트가 `../` 파일을 읽음) → 루트 `CLAUDE.md`의 사진 줄에 `worker/tests/fixtures/marks/` 예외가 있음, `docs/dev/experiments.md`에 "WRK-10" 절이 있음, `.env.example`에 `WORKER_MARK_INK_RATIO_MAX`·`WORKER_MARK_UNDERLINE_VERTICAL_JOIN`·`WORKER_MARK_SENTENCE_MIN_CHARS`가 있고 `WORKER_MARK_INK_VALUE_MAX`는 없음

## Deferred

- 굵은 글꼴·좁은 자간·흐린 사진에서 세로 팽창이 가짜 밑줄을 만드는지. 13장에는 그런 사진이 없다. 실제 오검출이 보이면 사진을 더해 이 회귀 자료로 다시 본다
- 페이지를 가로지르는 그림자 경계. 종이 밝기 닫기 커널 폭 안에서는 그림자 쪽이 잉크로 잡혀 긴 가로 띠가 될 수 있다. 13장에서는 잘못 잡음이 없었다
- 형광펜 색상 22~25(주황에 가까운 형광펜)를 놓칠 수 있다. 13장에는 노랑 형광펜만 있다
- 밑줄 LLM 보조 판별(SEO-21)과 이 회귀 자료로 비교하는 것
