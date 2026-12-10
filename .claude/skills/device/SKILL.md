---
name: device
description: 연결된 아이폰에 "인생문장 개발"(Debug, com.chaekmeokja.app.dev)을 깔고 이 Mac의 로컬 서버에 붙여 연다. DB·저장소 → 서버 → 워커 → 빌드 → 설치 → 열기를 단계마다 확인하고, 실패한 단계에서 멈춘다.
argument-hint: "[-screen <case>]"
---

# /device $ARGUMENTS

정식 앱("인생문장", `com.chaekmeokja.app`)은 그대로 두고, 개발 앱("인생문장 개발", `com.chaekmeokja.app.dev`)을 실기기에 깐다. 개발 앱은 Debug 빌드의 `DEV_API_HOST`(이 Mac의 `.local` 주소)로 서버를 부르고, 로그인 화면의 "개발용 로그인"으로 들어간다.

명령은 저장소 루트에서 돈다. 단계마다 "확인"이 통과해야 다음으로 간다. 통과하지 못하면 멈추고, 어느 단계에서 무엇이 왔는지 말한다.

## 지키는 것

- `.env`는 열지 않는다(읽기·`cat`·`grep`·`source` 모두). 있는지만 `test -f .env`로 본다. 설정이 맞는지는 서버 응답으로 본다.
- 비밀 값을 명령 인자·환경 변수·로그·보고에 넣지 않는다. 서버와 워커가 `.env`를 직접 읽는다.
- 이미 8080에서 도는 서버는 끄거나 다시 띄우지 않는다. 사람이 띄운 것일 수 있다. 확인만 하고 쓴다.
- 오래 도는 것은 이름 붙인 터미널 탭에서 돌린다(서버 "dev server", 워커 "dev worker"). 터미널 탭 도구가 없으면 백그라운드로.

## 1. 준비

- 호스트: `echo "$(scutil --get LocalHostName).local"`. 이 값을 `<HOST>`로 쓴다.
- `grep -n 'DEV_API_HOST = ' ios/Chaekmeokja.xcodeproj/project.pbxproj`가 `<HOST>:8080`인지 본다. 다르면 멈추고 사람에게 알린다(다른 Mac이다. 바꿀지는 사람이 정한다).
- `test -f .env`(서버가 `server/`에서 `../.env`로 읽는 파일). 없고 8080에 도는 서버도 없으면 서버를 띄우지 않고 멈춘다. 없지만 서버가 이미 돌면(다른 checkout에서 사람이 띄운 것) 그 서버를 쓰고 3의 확인으로 판단한다. 멈출 때는 사람에게 아래를 하라고 말한다.

  ```bash
  cp .env.example .env
  ```

  그다음 `.env`에서 `AUTH_DEV_LOGIN=true`, `S3_ENDPOINT=http://<HOST>:8333`으로 바꾼다(`.env.example`의 "실기기 개발 앱" 안내). 만들었다고 하면 1부터 다시.

## 2. DB·저장소

- `docker compose ps --status running --services`에 `postgres`와 `s3`가 없으면 `docker compose up -d --wait`.
- 확인: `curl -s -o /dev/null -w '%{http_code}' http://<HOST>:8333/healthz`가 `200`. 폰이 사진 저장소에 닿는 주소다.

## 3. 서버

- `lsof -nP -iTCP:8080 -sTCP:LISTEN`이 비어 있으면 "dev server" 탭에서 `cd server && ./gradlew bootRun`을 띄운다. 비어 있지 않으면 띄우지 않는다.
- 확인 (`/v1/app-config`): `curl -s -o /dev/null -w '%{http_code}' http://<HOST>:8080/v1/app-config`가 `200`. 띄운 직후면 몇 번 기다렸다가 다시 본다. 안 뜨면 bootRun 출력의 마지막 오류 줄만 말한다.
- 확인 (개발용 로그인): `curl -s -o /dev/null -w '%{http_code}' -X POST -H 'Content-Type: application/json' -d '{"token":"X"}' http://<HOST>:8080/v1/auth/dev/login`가 `422`(켜짐). 이름 규칙(영문 소문자·숫자·`-`)에 안 맞는 `X`라 개발용 로그인이 거절하고 계정은 생기지 않는다. 빈 본문 `{}`는 켜짐과 상관없이 422라 쓰지 않는다. `404`면 `.env`의 `AUTH_DEV_LOGIN`이 꺼져 있다. 사람에게 `true`로 바꾸고 서버를 다시 켜 달라고 말하고 멈춘다.

## 4. 워커

사진 분석(`analyze_photo`)과 문장 임베딩(`embed_highlight`)을 한다. 없으면 찍은 사진이 분석 중에 머문다.

- 이미 돌면(`pgrep -f chaekmeokja_worker`) 띄우지 않는다. 사람이 띄운 것일 수 있다.
- `.env`가 없으면 띄우지 않고 보고에 적는다.
- 띄우기: "dev worker" 탭에서 `cd worker && uv run --env-file ../.env python -m chaekmeokja_worker`. `.env`는 워커가 읽는다(`.claude/rules/worker.md`).
- 확인: 몇 초 뒤 탭의 출력과 `pgrep -f chaekmeokja_worker`를 본다. 워커는 잘 뜨면 아무것도 찍지 않고 돈다. 설정이 틀리면 첫 줄에 `설정 오류: <변수 이름>`을 찍고 끝난다(값은 찍지 않는다).
- `설정 오류: VOYAGE_API_KEY`면 사람에게 `.env`에 `VOYAGE_API_KEY`(AI로 고치기·추천까지 보려면 `ANTHROPIC_API_KEY`도)를 넣어 달라고 말한다. 키 값은 받지도 넣지도 않는다. 워커 없이 5로 이어 간다. 그 밖의 오류도 그 줄만 말하고 이어 간다.
- 키가 비었을 때(코드 동작, 보고에 한 줄로):
  - `VOYAGE_API_KEY`가 비면 워커가 시작하지 않는다. 사진 분석과 임베딩이 둘 다 안 된다.
  - `ANTHROPIC_API_KEY`가 비면 워커는 돈다. 문장과 표시 판별은 저장되고 추천 순위만 빈다(P-JOB-03). 서버의 AI로 고치기는 503 `AI_CORRECTION_UNAVAILABLE`. 워커가 잘 떴어도 이 키가 있는지는 알 수 없으니(`.env`를 읽지 않는다) 보고에 "비었으면 이렇게 됨"으로 적는다.

## 5. 빌드

```bash
cd ios && xcodebuild build -project Chaekmeokja.xcodeproj -scheme Chaekmeokja -configuration Debug -destination 'generic/platform=iOS' -derivedDataPath build/DerivedData -allowProvisioningUpdates -skipPackagePluginValidation
```

- 확인: `** BUILD SUCCEEDED **`. 그리고 `plutil -extract CFBundleIdentifier raw build/DerivedData/Build/Products/Debug-iphoneos/Chaekmeokja.app/Info.plist`가 `com.chaekmeokja.app.dev`. 서명 오류면 그 줄을 말한다(Xcode에서 팀 로그인이 필요할 수 있다).

## 6. 설치·열기 (`devicectl`)

- 기기: `xcrun devicectl list devices`에서 Reality가 `physical`이고 State가 `available`이나 `connected`인 아이폰(시뮬레이터 줄은 `simulated`). 없으면 멈추고 "폰을 연결하고 잠금을 풀어 주세요"라고 말한다. 여러 대면 사람에게 묻는다.
- 설치: `xcrun devicectl device install app --device <ID> ios/build/DerivedData/Build/Products/Debug-iphoneos/Chaekmeokja.app`
- 열기: `xcrun devicectl device process launch --terminate-existing --device <ID> com.chaekmeokja.app.dev`. `$ARGUMENTS`에 `-screen <case>`가 있으면 뒤에 붙인다(가짜 데이터로 그 화면만 연다, `ios.md` "띄워 보기").
- 확인: 두 명령이 오류 없이 끝난다. 열기가 잠금 때문에 실패하면 잠금을 풀어 달라고 하고 열기만 다시.

## 7. 보고

짧게, 단계마다 한 줄:

- 호스트, 기기 이름
- DB·저장소, 서버(`app-config` 200, 개발용 로그인 켜짐), 워커(띄움/이미 돔/못 띄움과 그 줄)
- 키가 비었을 때 되는 것 한 줄(4의 "키가 비었을 때")
- 설치한 앱: "인생문장 개발" `com.chaekmeokja.app.dev`
- 사람이 할 것: 폰에서 "개발용 로그인"을 눌러 이름을 넣으면 서재가 보인다. 처음이면 폰에서 로컬 네트워크 허용, 개발자 앱 신뢰(설정 > 일반 > VPN 및 기기 관리)가 필요할 수 있다.

## 하지 않는 것

- `.env` 읽기·만들기·고치기. 만드는 것은 사람이다.
- 사람이 띄운 서버·워커 끄기, 다시 띄우기.
- 정식 앱(`com.chaekmeokja.app`) 설치나 Release 빌드.
- 코드·설정 고치기. 이 스킬은 띄우기만 한다.
