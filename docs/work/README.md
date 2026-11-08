# 작업 폴더

동작을 바꾸는 일은 여기서 시작한다.

```
/design <하려는 일>   질문 대화로 intent.md, 묻지 않고 spec.md   브랜치 work/<폴더>/docs에 커밋 = 설계 대기열
                      사람은 intent와 위험 결정 한 라운드만 정한다. Verify와 depends는 verify-reviewer가 다시 본다
/queue                대기열에서 depends가 모두 머지된 설계를 순서대로 하나씩 꺼내, 폴더마다 새 세션에서 아래를 돌린다
  /slice <폴더>       단위로 나눠 plan.md. 묻지 않고, spec에 없어 정한 것은 report.md에
  /build <폴더>       Units마다 테스트(서브에이전트) → 구현 → 확인 → 리뷰 두 갈래 → 층 하나, 끝나면 스택 PR로
                      정한 것, 바꾼 것, 위험 판단(fixed/kept), 확인 안 한 것을 층마다 report.md에 더한다
  /ship <폴더>        CI를 기다려 검사하고 통과하면 스택 머지. 걸리면 두 번까지 스스로 고치고, 안 되면 Stopped를 남기고 다음으로
                      머지하면 report.md를 보여 주고 줄 수를 알린다
```

- **지금은 처음 만드는 단계다(사용자 없음).** 먼저 머지하고, 사람은 뒤에 report.md를 본다. 리뷰가 찾은 위험도 `/build`가 고칠지 둘지 정해 Risk decisions에 적는다. 출시 전에 다시 엄하게 한다([`dev/ideas.md`](../dev/ideas.md)).
- **사람이 하는 일은 셋이다.** 원할 때 설계하고 intent와 위험 결정을 정한다(잠정 ADR 채택, 새 인프라·유료 서비스 포함). 묶음이 끝나면 "몰아 보기"로 머지된 폴더의 Read first, kept 위험, Stopped를 한 번에 보고, 뒤집을 것은 `/design`이나 `fix/…` PR로 넘긴다. 스킬·CI를 바꾸는 PR을 "머지해"로 승인한다. 검사 스크립트의 오탐 고침은 사람을 기다리지 않는다(`dev/git.md` "PR"의 예외).
- **스킬은 묻지 않는다.** 모호하면 가정하고 report.md에 적은 뒤 이어 간다. `/ship` 검사에 걸리면 `/ship`이 두 번까지 고쳐 보고, 그래도 안 되면 `Stopped:`를 남기고 `/queue`는 다음 폴더로 간다. 되돌리기 어려운 것(머지된 마이그레이션, 채점 파일, 실패한 테스트)은 `/ship`의 기계 검사가 잡는다.
- **기계로 볼 수 있는 것은 스크립트가 본다.** 대기열 상태는 `scripts/queue_status.py`, 몰아 보기는 `scripts/review_digest.py`, 머지 검사는 `scripts/ship_check.py`·`red_check.py`(main의 것을 돌린다). 스킬은 돌리고 결과를 보여 준다. 멈춘 스킬은 report.md `Stopped:`에 적어 다음 `/queue`가 다시 꺼내지 않게 한다.
- **사람이 보는 곳은 intent, 위험 결정, 몰아 보기다.** spec의 Verify가 그대로 테스트되고 통과하면 머지한다. Verify는 사람 대신 쓴 쪽의 대화를 모르는 `verify-reviewer`가 빠진 시나리오를 본다. 위험 라운드에서 빠져 묻지 않고 정한 위험 결정은 `/slice`가 Read first로 올린다. 테스트는 구현을 모르는 서브에이전트가 쓰고, 구현은 테스트 커밋의 판정 줄을 고칠 수 없다([`dev/testing.md`](../dev/testing.md) "Changing tests after the test commit", `/ship`이 diff로 검사).
- **구현은 한 번에 하나, 폴더마다 새 세션이다.** 설계는 몇 개든 쌓아도 되지만, 마이그레이션 번호와 공통 코드가 겹치므로 `/queue`는 하나를 머지하거나 멈춘 뒤 다음을 꺼낸다. 순서는 `queue_status.py`가 정한다: depends가 모두 머지된 것 중 spec `roadmap:` 번호 → 폴더 날짜. `/queue`를 부른 세션은 지휘만 하고, 폴더 하나는 새 세션 하나가 `/slice`부터 `/ship`까지 맡는다. 서브에이전트에 맡기지 않는 것은 그 안에서 `/build`가 `test-writer`와 리뷰어를 다시 불러야 하기 때문이다. 폴더 하나만 바로 하려면 `/slice <폴더>`를 부른다(뒤는 이어서 돈다).
- **찾은 문제는 PR에 묻히지 않게 [`dev/lessons.md`](../dev/lessons.md)에 쌓는다.** 같은 종류가 두 번 쌓이면 `/queue`가 폴더를 머지할 때마다 막는 법(지침·스킬·검사)으로 옮기는 PR을 올린다(`/queue` "승격").
- **기능 버그는 묶음 끝에 몰아 찾는다.** 로드맵에서 함께 써 볼 수 있는 기능 묶음이 끝나면 여러 기능을 잇는 시나리오 테스트, 부하 측정, (앱이 생기면) QA를 한다. 이때 묶음에 든 폴더들의 report.md(Assumptions, Not tested)부터 본다. 찾은 문제는 `fix/…` PR로 고치고 lessons.md에 한 줄 더한다.

## 몰아 보기

사람이 머지된 일을 한 번에 보는 자리다. 로드맵의 기능 묶음이 끝났을 때(보고 싶으면 아무 때나) 채팅에 "몰아 보기"라고 한다. 한 번에 30줄까지만 보인다.

1. `python3 -I scripts/review_digest.py`가 두 곳을 모아 번호 붙인 한 목록으로 보인다(Read first는 폴더마다 다섯 줄, kept는 Low와 같은 스택의 뒤 단위가 다룬 것을 빼고, 모두 30줄까지. `--all`이면 다): `origin/main`의 작업 폴더 중 `Reviewed:`가 없거나 none인 report.md의 Read first와 Risk decisions `kept`, 그리고 머지 전에 멈춘 폴더(로컬 `work/<폴더>/*` 브랜치의 report.md `Stopped:`)의 Stopped와 Read first.
2. 사람은 번호로 답한다: 괜찮음, 뒤집기(동작을 바꾸면 `/design`, 작으면 `fix/…` PR), 이어 가(머지 전에 멈춘 폴더면 채팅으로 "이어 가 <폴더>" → `/build` 이어 가기가 Stopped를 none으로 되돌리고 이어 간다).
3. 머지된 폴더마다 report.md의 `Reviewed: none`을 날짜로 바꾸는(줄이 없으면 더하는) 폴더 없는 PR 하나를 올린다(`docs(work): 몰아 보기 <날짜>`). 다음 몰아 보기에는 그 뒤에 머지된 것만 나온다. Linear에 열린 `몰아 보기` 이슈가 있으면 이 PR 본문에 `Fixes SEO-<n>`, 뒤집기로 넘긴 것은 각각 `설계` 또는 `정리` 라벨 이슈로 만든다.

## Linear

할 일과 상태는 Linear 팀 `SEO`(https://linear.app/seonghun95)에서 본다. 명세와 결정은 작업 폴더에만 쓰고, 이슈에는 폴더 경로만 적는다.

- 작업 폴더 하나 = 이슈 하나. spec 머리의 `linear:` 줄이 그 이슈다. 프로젝트는 도메인으로 고른다: 서버 모듈 → `책먹자 서버`, `worker` → `책먹자 워커`, `ios` → `책먹자 iOS`. 시안은 `책먹자 디자인`, 폴더 없는 도구 일은 `책먹자 개발 도구`.
- 라벨: `설계`(`/design` 할 일), `실험`, `결정 필요`(사람이 정하거나 승인해야 가는 일), `몰아 보기`, `정리`.
- PR 본문의 `Linear:` 줄이 이슈와 잇는다. 스택은 맨 위 층만 `Fixes SEO-<n>`, 아래 층은 `Part of SEO-<n>`. GitHub 연동이 켜져 있으면 머지 때 이슈가 Done이 된다.
- 스킬은 Linear 도구가 있을 때만 이슈를 만들고 고친다. 없으면 건너뛰고 `linear: none`으로 둔다. Linear가 없다고 멈추지 않는다.

## 폴더

- 일 하나에 폴더 하나, PR 스택 하나. 이름은 `<YYYY-MM-DD>-<도메인>-<짧은 이름>`(예: `2026-12-10-reminder-30min-notice`). 날짜는 시작한 날, 도메인은 서버 모듈 이름이나 `ios`, `worker`.
- 파일은 넷.

| 파일 | 답하는 질문 |
| --- | --- |
| `intent.md` | 왜 하나, 무엇이 달라지면 되나, 완료 기준(Problem, Outcome, Done when, Out of scope) |
| `spec.md` | 어떻게 동작하나: API·데이터 설계와 정한 것(Design, Decisions, Verify, Deferred) |
| `plan.md` | 어떤 단위로 나눠 만드나(Current state, Shape, Verify, Units, App-only, Rejected, Deferred) |
| `report.md` | 만들면서 무엇을 정하고 무엇을 못 했나(Read first, Assumptions, Changes, Risk decisions, Not tested). 사람은 머지된 뒤 Read first부터 본다. `/slice`가 만들고 `/build`가 더한다 |

intent·spec 틀은 `/design`, plan 틀은 `/slice` 스킬 안에 있다. 테스트 작성자와 리뷰어 셋(`/design`의 `verify-reviewer`, `/build`의 둘)은 `.claude/agents/`에, 테스트·마이그레이션 파일을 다룰 때 읽히는 규칙은 `.claude/rules/`에 있다. 두 스킬이 같이 쓰고 사람이 읽는 report.md 틀은 [`templates/report.md`](templates/report.md), PR 본문 틀은 `.github/pull_request_template.md`에 있다.

- 같은 기능을 다시 바꾸면 새 폴더를 만든다. 머지된 폴더는 기록으로 두고, 새 spec 맨 위에 `previous:`로 이어받는 폴더를 적는다.
- **스택**: 맨 아래가 문서 층(`work/<폴더>/docs`: intent, spec, plan)이고, 그 위로 plan의 단위 하나가 PR 하나(`work/<폴더>/<단위 이름>`)다. 단위가 하나뿐이면 문서 PR과 구현 PR 둘이다.
- 구현하다 plan과 달라지면 그 단위의 층에서 report.md Changes에 한 줄 더한다. plan은 고치지 않는다. 진행 체크는 하지 않는다. 진행은 스택 PR이 보여 준다.
- 폴더 없이 하는 것: 문서 오타, 주석, CI·도구 손질(`.claude/`, `.github/`, `scripts/`), 채점 파일(`testing.md` "Machine checks"), 의존성 패치 버전, 몰아 보기의 `Reviewed:` 줄. `/ship`이 이런 변경에서 멈추고, Verify ID가 서버·iOS 테스트에 없으면 멈추므로 작업 폴더로 하지 않는다. ios 폴더는 서버처럼 `/queue` → `/ship`으로 머지하고(`ios-ci`), worker 폴더는 아직 `/queue`가 꺼내지 않는다.

## 기능 ID 읽는 법

- **ID**: `영역-번호`. AUTH(계정), LIB(서재·책), SES(독서 세션), CAP(촬영), REV(되짚어 보기), ACT(해보기), MY(내 문장·내 해보기), RVW(복습), SET(설정), IOS(앱 기반: 어느 기능에도 속하지 않는 iOS 뼈대. 화면 기능은 그 기능의 ID). 정책은 `P-` 접두어(`P-SES-02`).
- **사용자 스토리**: "사용자는 \~할 수 있다" 한 문장. 화면 ID(S01\~S19)는 [`common/screens.md`](../common/screens.md)와 같다.
- **완료 기준**: 그대로 테스트 케이스가 될 수 있게, 확인 가능한 동작으로 쓴다. 숫자는 정책 ID로 가리킨다.
- **결번**: 지운 ID는 다시 쓰지 않는다. 테스트 이름에 ID가 들어가기 때문이다.
- **범위**: MVP만 다룬다. 다음 버전 후보는 [`product/concept.md`](../product/concept.md)의 "MVP에서 하지 않을 것"을 따른다.

## 옛 형식 폴더 (2026-10-30)

MVP 기획을 옮겨 둔 폴더다. intent는 링크뿐이고 요구사항과 설계가 spec 하나에 들어 있다. 기능마다 `/design`으로 다시 검토해 새 폴더로 옮기고, 새 폴더가 머지되는 PR에서 옛 폴더를 지운다. 옮기기 전까지는 이 spec이 그 기능의 기준이다.

| 폴더 | ID | 내용 | 도메인 |
| --- | --- | --- | --- |
| [`2026-10-30-auth`](2026-10-30-auth/spec.md) | AUTH | 인증과 계정 연결. AUTH-01·02 구현됨. AUTH-04는 [`2026-11-04-user-settings`](2026-11-04-user-settings/spec.md)로 옮김 | `auth` |
| [`2026-10-30-session-capture`](2026-10-30-session-capture/spec.md) | SES, CAP | 독서 세션과 촬영. SES는 [`2026-11-05-session-reading`](2026-11-05-session-reading/spec.md), CAP는 [`2026-11-05-photo-capture`](2026-11-05-photo-capture/spec.md)로 옮김. 모두 옮겼으니 폴더는 사람이 지운다 | `session`, `photo` |
| [`2026-10-30-review`](2026-10-30-review/spec.md) | REV | 되짚어 보기. [`2026-11-05-review-look-back`](2026-11-05-review-look-back/spec.md)로 옮김. 폴더는 사람이 지운다 | `review` |
| [`2026-10-30-action`](2026-10-30-action/spec.md) | ACT, MY-06~09 | 해보기. [`2026-11-05-action-suggest`](2026-11-05-action-suggest/spec.md)로 옮김. 폴더는 사람이 지운다 | `action` |
