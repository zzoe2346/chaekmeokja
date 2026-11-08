# 0031. iOS CI는 개발 Mac의 셀프 호스티드 러너에서 돌리고, ios 작업 폴더도 자동 머지한다

- 상태: 채택
- 날짜: 2026-11-08

## 맥락

- 2026-11-05에는 "iOS는 CI 없이 로컬 Xcode만, 사람이 머지"로 정했다. 그래서 ios 작업 폴더는 `/queue`로 머지까지 갈 수 없었다.
- #142 뒤로 서버 CI가 개발 Mac의 셀프 호스티드 러너에서 돈다(`docs/dev/git.md` "CI 러너").

## 결정

- `.github/workflows/ios-ci.yml`의 `ios-test`가 늘 `[self-hosted, macOS]`에서 포맷 검사와 테스트를 돌린다. GitHub macOS 러너는 쓰지 않는다.
- `changes` 잡이 `ios/` 변경이 없으면 `ios-test`를 건너뛴다(`server-ci.yml`과 같은 모양).
- 결과 묶음은 `scripts/xcresult_junit.py`가 JUnit XML로 바꿔 `ios-junit` 아티팩트로 올린다. `/ship` 검사 V가 이것을 읽는다.
- ios 작업 폴더도 서버처럼 `/queue` → `/slice` → `/build` → `/ship`으로 머지한다. SEO-25를 이 결정이 흡수한다.

## 근거

| 후보 | 장점 | 단점 |
| --- | --- | --- |
| **셀프 호스티드 Mac** (고름) | 돈이 들지 않는다. Xcode와 시뮬레이터가 이미 있다 | Mac이 꺼지거나 잠들면 CI가 기다린다 |
| GitHub macOS 러너 | 늘 돈다 | 분당 요금이 리눅스 러너보다 훨씬 비싸다 |
| 로컬 Xcode만, 사람이 머지 | 설정할 것이 없다 | 사람이 매번 확인하고 머지해야 한다 |

## 대가와 재검토 조건

- Mac이 꺼져 `/ship`의 CI 기다림이 자주 길어지면 GitHub macOS 러너를 다시 본다.
- 저장소 보호 규칙의 필수 검사에 `changes`·`ios-test`를 더하는 것은 사람이 한다(GitHub 설정).
