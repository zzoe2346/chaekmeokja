# Intent: iOS 기반 결정과 빈 앱 뼈대

## Problem

- iOS 코드가 아직 없다. 최소 iOS 버전, 프로젝트 관리, 패키지, 상태 관리, 포맷·린트, 테스트 방법이 정해지지 않아 컴포넌트(SEO-26)와 화면(SEO-27)을 시작할 수 없다([`open-questions.md`](../../open-questions.md) "개발"의 "iOS 프로젝트").
- 옛 초안(닫은 #21, ADR 0019~0022)은 main에 들어오지 않았고, API 클라이언트를 손으로 쓴다는 결정은 지금 방향(OpenAPI에서 생성)과 반대다.
- 하네스가 ios를 막는다. `queue_status.py`는 ios 폴더를 `skipped`로 보고, `/ship` 검사 3은 `ios/` 변경을 막는다. 그래서 ios 작업 폴더는 `/queue`로 머지까지 갈 수 없다.

## Outcome

- iOS 기반 결정이 한곳(`ios/CLAUDE.md`와 ADR)에 있고, `open-questions.md`의 iOS 항목이 사라진다.
- `ios/`에 빈 앱 뼈대가 있고, 시뮬레이터에서 빌드·테스트·포맷 검사가 명령 하나씩으로 돈다.
- 개발 Mac 셀프 호스티드 러너의 `ios-ci`가 `ios/` 변경 PR에서 빌드·테스트·포맷 검사를 돌린다.
- ios 작업 폴더도 서버처럼 `/queue` → `/slice` → `/build` → `/ship`으로 머지까지 간다.

## Done when

- 최소 iOS 버전, 프로젝트 관리, 패키지 나누기, 상태 관리, API 클라이언트 생성 도구, 포맷·린트, 테스트 도구가 `ios/CLAUDE.md` "정한 것"과 ADR에 적혀 있다. `open-questions.md`에서 iOS 항목을 지웠다.
- `ios/`에 앱 타깃, 로컬 패키지, 테스트 타깃이 있고, 빈 앱이 시뮬레이터에서 뜬다.
- `ios/CLAUDE.md`에 적힌 빌드·테스트·포맷 명령이 이 Mac에서 통과한다. 포맷 규칙을 어긴 파일이 있으면 포맷 검사가 실패한다.
- 테스트 이름에 기능 ID를 넣는 규칙이 있고, 하네스가 그 이름으로 Verify ID를 찾는다.
- `ios-ci`가 셀프 호스티드 러너에서 `ios/` 변경 PR마다 돈다. `ios/` 변경이 없으면 건너뛴다.
- 하네스(`queue_status.py`, `ship_check.py`, 관련 스킬·문서)가 ios 폴더를 서버 폴더처럼 다룬다. 이 변경과 `ios-ci`는 이 폴더의 `/slice`보다 먼저 폴더 없는 도구 PR로 머지된다. 워커는 같은 틀에 나중에 더할 수 있다.

## Out of scope

- API 클라이언트 생성 코드. SEO-15(서버 OpenAPI 내보내기) 뒤 별도 폴더에서 한다. 이번에는 생성 도구만 정한다.
- Apple 로그인, 키체인 토큰 저장
- 디자인 시스템 토큰과 컴포넌트 7종(SEO-26), 화면(SEO-27)
- 실기기 배포, 서명, TestFlight
- 워커의 하네스 지원(워커 설계 뒤)
