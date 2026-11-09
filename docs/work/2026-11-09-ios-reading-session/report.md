# Report: 독서 세션 화면 (책 고르기, 독서 중, 촬영·업로드, 되짚어 보기)

plan: [plan.md](plan.md) · Stack: #219~#221, #223~#232

Stopped: ship: 스크립트 의심 검사 V server-ci 결과를 맨 위 층에서만 받음
Reviewed: none

## Read first
- ship: 스크립트 의심 검사 V. `ship_check.py`가 종료 코드 2로 끝남: `server-ci.yml 테스트 결과(server-test-results) 받기 실패: no valid artifacts found to download`. 그 밖의 FAIL은 없음(검사 0~6 통과, red 13층 모두 구현 전 실패). `download_junit`은 맨 위 층(#232, run 42618049790)의 server-ci에서만 결과를 받는데, server-ci의 `changes`는 PR 기준 층 대비 `server/` 변경만 보고 server-test를 건너뜀. 이 스택의 서버 변경은 #220(단위 1)뿐이고, #220의 server-ci(run 42618058012, 7731a37)는 success이며 `server-test-results`에 V60 두 테스트가 있고 실패 0개. 스크립트가 서버를 바꾼 층의 결과를 받게 고쳐야 함
- 2: 머지된 LIB-03 V28·V29·V31·V32·V33이 "책 있는 서재(읽는 책 1, 다 읽은 책 4)에서 독서 시작 → 책 추가 시트"를 판정해 이 층에서 실패함. spec SES-01은 같은 입력에 책 고르기 시트. 판정 줄은 그대로 두고 서재 준비만 책 없는 서재로 바꾸는 폴더 없는 PR #218을 올림. #218 머지 뒤 단위 3부터 이어 감 (spec과 부딪힘)
- design: 갈 곳 없는 사진(세션 없어짐, 마친 세션, 한도, 413·422)은 큐에서 지움 (spec Decisions, 위험: 작업유실)
- design: 큐의 같은 사진은 한 번에 한 단계만 돌아 PUT이 둘 뜨지 않게 함 (spec Decisions, 위험: 동시성)
- design: 외 4개는 spec Decisions (마치기 키, 사진 키 만드는 때, 다시 부르기 간격, 흐림 기준 칸)
- 1: `/app-config` `blurWarnBelow`는 문서에서 필수가 아닌 칸임. spec "이미 나간 앱"은 "깨지는 것이 없다"지만 필수로 두면 머지된 앱 테스트가 깨짐 (spec과 어긋남, Changes 1)
- slice: 단위가 12개라 폴더를 둘(세션·촬영·업로드 / 되짚어 보기)로 나눴어야 했음. 그대로 진행

## Assumptions
- slice: 업로드 큐(단위 4·5)를 S05(단위 6) 앞에 둠 (S05 사진 수와 독서 끝 갈 곳이 큐를 봄)
- slice: V14(사진 수가 확정 즉시 늚)는 촬영이 생기는 단위 8에 둠 (확정이 처음 생기는 곳)
- slice: V41(바뀐 사진 캐시 지우기)은 단위 5에서 큐에 `replacesPhotoId`로 바로 넣어 확인함 (다시 찍기 화면은 단위 12)
- slice: V65(로그에 본문·서명 주소 없음)는 V29·V34·V58 시나리오가 모두 생기는 단위 11에 둠
- slice: V73(깨진 세션 json)은 마치기 키가 생기는 단위 11에 둠 (`nextShotOrder` 부분은 단위 6에서도 생기지만 한 줄은 한 단위에)
- 2: 책 고르기의 404 뒤에는 읽는 책 첫 쪽만 다시 부름. 펼친 다 읽은 책 목록은 그대로 (spec "목록을 다시 불러온다"에 범위 없음)
- 2: 404·연결 실패가 아닌 세션 시작 에러(5xx, 다른 4xx)는 모두 "잠시 뒤에 다시 해 주세요" (spec은 5xx만 적음)
- 3: 시작 모드 201 뒤에는 시트를 먼저 닫고 서재를 다시 부른 다음 세션을 시작함. 머지된 LIB-03 V29가 시작 모드 201 → 시트 닫힘을 판정함
- 3: 시트가 닫힌 뒤 세션 시작이 실패하면 서재 "독서 시작" 위에 문구를 보임("인터넷에 연결되어 있지 않아요" 또는 "잠시 뒤에 다시 해 주세요"). 독서 시작을 다시 누르면 지움 (spec에 없음)
- 3: 이어서 하기의 해보기 줄은 눌러도 아무 일 없음. 갈 화면(S10)은 이 폴더 밖
- 4: 한 번 돌기에서 사진은 단계를 이어서 감(등록 201 → 같은 돌기에서 PUT 맡기기). PUT 끝은 백그라운드 전송의 끝 알림을 기다리고, 큐를 다시 만들 때 시스템에 그 PUT이 없으면 완료 통보를 부름 (spec "트리거마다 단계 한 번"을 단계별로 읽음)
- 4: PUT 실패와 완료 통보 409 `UPLOAD_NOT_FOUND` 뒤 곧바로 같은 키로 다시 등록하는 것은 트리거마다 사진 하나에 한 번. 또 실패하면 다음 트리거까지 `captured`에 머묾
- 4: "연결 복구 알림"은 `NWPathMonitor`가 끊김 뒤 연결됨을 볼 때. 테스트는 `trigger()` 호출로 봄
- 5: 앞으로 올 때 기기 사진 지우기는 `localPhotoCacheDays`·`localPhotoCacheMB`가 둘 다 있을 때만. 설정이 없으면 지우지 않음(못 지우는 쪽으로만 틀림)
- 5: 1MB는 1024 × 1024바이트, 크기는 `photo.jpg` 파일 크기. 날수로 먼저 지우고 남은 것으로 크기를 셈
- 5: 다시 찍기로 바뀐 사진은 `uploaded`일 때만 지움(올라가는 중인 사진의 폴더는 지우지 않음)
- 6: S05 책 제목은 세션 응답에 없어 `GET /books/{bookId}`로 받음. 받지 못하면 제목 없이 그림
- 6: 처음 누른 독서 끝 시각을 세션 json(`endedAt`)에도 둠. 앱이 죽었다 다시 열어도 같은 값 (spec은 다시 해 보기만 적음)
- 6: 다음 사진 자리는 max(세션 json, 서버 `photoCount` + 1, 큐에 든 이 세션 사진 다음 자리)
- 6: 서재 문구("독서를 찾지 못했어요")는 독서 시작을 누르거나 앱이 뒤로 가면 지움
- 6: 들어올 때 세션을 불러오지 못하면 문구와 "다시 해 보기"(다시 불러오기)
- 7: 문서 영역은 긴 변 1024로 줄인 이미지에서 찾음(모서리는 정규화 좌표). 넓이가 사진의 5% 미만이거나 짧은 변이 긴 변의 20% 미만이면 보정하지 않고 원본을 씀 (spec은 "못 찾으면 원본"만 적음)
- 8: app-config에 `thumbnailSeconds`가 없으면 카드가 뜨자마자 확정, `blurWarnBelow`가 없으면 흐림 카드 없음, `maxPhotosPerSession`이 없으면 앱이 막지 않음(서버 409가 막음). 옛 캐시에서만 생김
- 8: 확정 뒤 큐 돌기는 `AppModel.triggerUploads()`로 부름(spec "새 사진을 넣을 때")
- 8: 다시 찍기 모드(`CaptureMode.retake`)는 모델에만 둠. 여는 곳은 단위 12
- 8: 큐 한도 알림은 구독 중일 때만 받음. S05가 안 보이면 알림을 버리고 사진 수만 줄어 있음
- 9: "소화 중" 띠는 기기에서 셈(registered 뺀 사진 중 ready·low_ocr·failed가 아닌 것이 있으면). 서버 `progress.total`은 registered도 세어 spec 문구 "`progress.ready` < `progress.total`"대로 하면 V45 대조군(띠 없음)과 어긋남
- 9: ETag는 받은 그대로(따옴표 포함) `If-None-Match`에 보냄. 304 뒤에도 같은 값. 간격은 지난 불러오기(성공·304·실패) 시각부터 잼
- 9: 쪽수 범위 1~9999는 계약 값(서버 검증과 같음)으로 앱에 둠
- 9: 생성 클라이언트가 304와 ETag를 몰라 되짚어 보기 불러오기는 원시 요청(`rawExchange`, 응답 헤더 포함)으로 읽음
- 10: 다른 문장은 사진마다 한 번만 받음(접었다 펼쳐도 다시 부르지 않음)
- 10: 나누기는 문장을 받은 뒤에만 함(나뉜 줄에 글을 보이려고). 받지 못하면 문구만
- 10: 직접 입력 길이는 앞뒤 공백을 지운 글의 글자(Character) 수. 설정이 없으면 저장 꺼짐
- 11: 저장하는 넘기기는 `next()`·`previous()`(async). 단위 9의 `showNext()`는 저장 없는 넘기기로 남김
- 11: 건너뛰기는 `selections`와 `manualTexts`를 비우고 `skipped: true`. 그 사진에서 다시 고르면 `skipped`는 false. 마지막 사진의 건너뛰기는 저장만 하고 머묾
- 11: 마치기 409 `REVIEW_NOT_READY`·`INVALID_STATE` 뒤에도 키를 그대로 둠(spec은 200에서만 지움). 409 `SESSION_CLOSED`면 키를 지우고 닫음
- 11: 사진 저장과 마치기는 생성 클라이언트가 본문(`JsonNode`)과 헤더 이름을 다루기 어려워 원시 요청으로 보냄
- 12: 다시 찍기는 `ReviewModel.retake()`가 `CaptureModel`을 retake 모드로 만들어 S08 위에 띄움. `photoCount`는 0을 넘김(retake 모드는 한도를 보지 않음)
- 12: "올리는 중" 자리는 큐 단계와 상관없이 옛 사진이 서버 목록에 남아 있는 동안 둠. 바꿀 사진이 `uploaded`가 되면 `pollAfterMs`가 없어도 목록을 한 번 다시 받음
- 12: 바뀌는 중인 자리에서는 "다시 찍기"·직접 입력·건너뛰기를 숨김(spec에 없음, 같은 자리를 두 번 처리하지 않게)
- 2: 로그인 화면으로 바뀌면 떠 있는 세션 화면을 닫음. 세션 화면 안 경로 바꾸기는 `AppModel.routeSession(_:)` (spec "띄우는 곳은 하나"를 지키려고 띄우기와 나눔)

## Changes
- 1: `/app-config`의 `blurWarnBelow`를 문서에서 필수가 아닌 칸으로 둠(`Policies`에 `@JsonInclude(NON_NULL)`, `@Nullable Double`). 값은 늘 내려감. 이미 머지된 `AuthHeaderTests`(IOS-12 V4)가 이 칸 없는 JSON을 생성 클라이언트로 읽어, 필수면 디코딩이 깨짐
- 1: 위 이유로 V60 테스트의 "openapi `required`에 있다" 판정을 푸시 전에 test-writer가 빼고 다시 커밋함. spec V60은 "칸이 있다"만 요구함
- 1: 앱 `AppConfigAPI.appConfig()`를 생성 타입 대신 원시 JSON(`getJSON`)으로 읽게 바꿈. 새 정책 칸이 없는 응답·옛 캐시는 nil
- 1: 앱 `AppConfig`에 뒤 단위가 쓸 사진·되짚어 보기 정책 칸(`thumbnailSeconds`, `maxPhotosPerSession`, `localPhotoCacheDays`·`MB`, `manualTextMaxLength`, `reviewManualTextsMax`)을 함께 더함 (plan은 단위 5)

- 12: `docs/common/screens.md`의 S08 → S06 다시 찍기를 실선으로 바꾸고 "확실하지 않은 이동" 줄을 지움. S05 줄에 "닫기 없음"을 더함(spec 문서 수정 요구)
- 4: `meta.json`에 spec 표에 없는 `uploadUrl`·`uploadHeaders`를 둠. `registered`에서 앱을 다시 열어도 PUT을 띄우려고. 파일 보호·백업 제외 안이고 `description`에서 뺌
- 4: 사진 등록은 생성 클라이언트가 201을 몰라(문서는 200만) 원시 요청(`rawSend`)으로 보냄. `rawSend`에 헤더 인자를 더하고 내부 공개로 바꿈
- 4: 갈 곳 없는 사진 지우기(409 `SESSION_CLOSED` 등)를 이 층에 넣음. 그래서 plan이 단위 5에 둔 V34, V69 테스트를 단위 4 테스트 커밋(`UploadDeadEndTests`)으로 옮김. 단위 5에 두면 구현 없이 통과함
- 7: V26 테스트에 세로로 긴 모서리 경우를 더함. 4:3 사진은 보정하든 안 하든 2048×1536이라 보정이 쓰였는지 보지 못함

- ship: 검사 1 #220 server-test가 전체 실행에서 `too many clients already`(AUTH-04, RVW-01)로 실패. 0.42 컨텍스트를 풀 1개, 쉬는 연결 0개로 두는 `준비 고침` 커밋을 단위 1 층에 더함(판정 줄 그대로)

## Risk decisions

| Risk | Severity | Decision | Why | PR |
| --- | --- | --- | --- | --- |
| 계약: spec 본문이 `blurWarnBelow` 필수 여부를 적지 않음 | Medium | kept | spec은 고치지 않음. Read first와 Changes에 적음 | 1 |
| `Policies` 전체 `@JsonInclude(NON_NULL)`이 앞으로 더할 `@Nullable` 칸을 조용히 뺌 | Low | kept | 지금 nullable 칸은 하나뿐이고 주석에 이유를 적음 | 1 |
| 시작 요청 중 "새 책 추가"를 누르면 책 추가 시트와 세션 화면이 겹침 | Medium | fixed | 요청 중에는 "새 책 추가"를 무시함 | 2 |
| `.addAndStart` 모드를 아무도 읽지 않아 201 뒤 시작이 안 감 | Medium | kept | 단위 3(V7)이 붙임 | 2 |
| 책 고르기 시트가 닫히는 동안 책 추가 시트를 열면 SwiftUI가 버릴 수 있음 | Medium | fixed | "새 책 추가"는 시트의 `onDismiss` 뒤에 엶 | 2 |
| 책 고르기 시트가 닫히는 동안 세션 전체 화면을 띄움(201 뒤) | Medium | kept | V3이 시작 직후 `presentSession`을 판정함. 실제 표시는 App-only로 확인 | 2 |
| 첫 읽는 책 목록 실패를 삼켜 빈 시트만 남음 | Medium | fixed | "책을 불러오지 못했어요. 당겨서 다시 해 주세요"와 당겨서 새로 고침 | 2 |
| 다 읽은 책 첫 요청 실패 뒤 다시 펼칠 수 없음 | Low | fixed | 실패하면 접어 둠 | 2 |
| 로그아웃 뒤 늦은 시작 응답이 세션 화면을 띄울 수 있음 | Low | kept | 서재 모델은 `[weak self]`이고 로그인 화면으로 가면 세션 화면을 닫음 | 2 |
| 404 뒤 다시 부르기와 다음 쪽 부르기가 겹치면 커서가 어긋남 | Low | kept | 같은 책은 `known`으로 거름 | 2 |
| 시작 모드 201 뒤 세션 시작이 실패하면 닫힌 시트에만 문구가 남아 안 보임 | Medium | fixed | 서재 독서 시작 위에 문구를 보임 | 3 |
| 독서 끝 직전에 보낸 `GET /library`가 늦게 오면 끝난 세션의 `.reading`을 다시 띄울 수 있음 | Medium | kept | 세션 끝이 생기는 단위 6에서 막음. 지금은 S05 자리 화면에 닫기가 있음 | 3 |
| 해보기 줄은 버튼이지만 눌러도 반응 없음 | Low | kept | S10은 이 폴더 밖 | 3 |
| 첫 잠금 해제 전에 깨어나 `meta.json`을 못 읽으면 사진 폴더를 지움 | High | fixed | 파일이 없을 때만 지우고, 못 읽은 것은 남겨 다음 트리거에 다시 읽음 | 4 |
| PUT이 계속 403이거나 `UPLOAD_NOT_FOUND`가 계속 오면 트리거 없이 등록·PUT을 되풀이 | Medium | fixed | 곧바로 다시 하기는 트리거마다 한 번 | 4 |
| 단계가 도는 중이거나 `put`을 적기 전에 온 PUT 끝 알림을 버림 | Medium | fixed | `put`을 먼저 적고 PUT을 맡김. 도는 중에 온 알림은 그 단계 뒤에 넘김 | 4 |
| 큐가 생기기 전(백그라운드 깨움 직후)에 온 PUT 끝 알림이 사라짐 | Medium | fixed | `AppModel`이 모아 두었다가 큐를 만들 때 넘김. 끝 알림 처리는 앱을 만들 때 넣음 | 4 |
| 시스템 완료 처리를 끝 알림을 넘기기 전에 부르거나, 순서가 바뀌면 영영 안 부름 | Medium | fixed | 넘기는 중인 알림을 기다린 뒤 한 번 부름. 어느 쪽이 먼저 와도 부름 | 4 |
| 사용자가 바뀐 뒤 앞 큐가 새 토큰으로 404를 받아 앞 사용자 사진을 지움 | Medium | fixed | 앞 큐를 `stop()`. 멈춘 큐는 서버를 새로 부르지 않고 폴더를 지우지 않음 | 4 |
| 앞으로 옴·연결 복구·사용자 바뀜·백그라운드 깨움 연결을 보는 테스트 없음 | Medium | kept | 테스트는 큐를 직접 부름. 실제 연결은 App-only(CAP-04) | 4 |
| 404·422를 받으면 사진을 되돌릴 수 없게 지움 | Low | kept | spec Decisions(갈 곳 없는 사진) | 4 |
| 로그아웃 `removeAll()`과 큐 멈춤 사이에 넣은 사진이 지운 폴더를 되살림 | Medium | fixed | `removeAll()`이 큐를 멈추고, 멈춘 큐는 넣기를 거절 | 5 |
| 다시 찍기 등록이 올라가는 중인 옛 사진 폴더를 지움 | Low | fixed | `uploaded`일 때만 지움 | 5 |
| `.loggedOut` 뒤 바로 같은 사용자로 다시 로그인하면 새 큐가 지워지는 중인 `uploaded` 항목을 읽을 수 있음 | Medium | kept | `uploaded` 항목만 겹치고, `localImage`는 파일이 있는지 보고 지우기는 없는 파일을 건너뜀. 안 올라간 사진은 그대로 | 5 |
| 사용자가 한 `logout()`이 안 올라간 사진이 있어도 폴더를 지움 | Medium | kept | 큐가 비어야 로그아웃되게 막는 것은 ⑤(SET-04). 지금 화면에서 부르는 곳이 없음 | 5 |
| 첫 독서 끝 시각이 모델에만 있어 앱이 다시 열리면 새 시각으로 보냄 | Medium | fixed | 세션 json에 둠 | 6 |
| 세션 json을 읽지 못하면(잠김) 1부터 덮어써 사진 자리가 겹칠 수 있음 | Low | fixed | 읽지 못하면 덮어쓰지 않고, 큐에 든 사진 다음 자리보다 작게 주지 않음 | 6 |
| 서재 문구를 행이 사라질 때 지워 일찍 사라지거나 늦게 다시 보임 | Low | fixed | 독서 시작이나 앱이 뒤로 갈 때 지움 | 6 |
| 세션 화면을 닫은 직후 늦은 `GET /library`가 끝난 세션을 다시 띄울 수 있음(단위 3) | Medium | kept | 닫은 뒤 서재가 다시 불러 앞 응답은 버려짐. 남은 틈에 떠도 S05가 `GET /sessions`로 `.review`·`.summary`로 보냄 | 6 |
| 닫기 버튼 없음, "서재로 돌아가기"·404 문구 연결은 뷰라 테스트가 안 봄 | Medium | kept | 모델 호출까지만 테스트. 화면은 App-only | 6 |
| 잘못 찾은 모서리로 한 줄짜리 이미지가 나와 PUT까지 감 | Medium | fixed | 넓이·비율 하한 아래면 원본 | 7 |
| 원본 크기 비트맵을 문서 인식용으로 한 번 더 만들어 메모리가 커짐 | Medium | fixed | 긴 변 1024로 줄여 넘김 | 7 |
| EXIF 방향 5~8(좌우 뒤집힘) 테스트 없음 | Low | kept | `applyOrientationProperty`가 처리. 기기 사진은 App-only | 7 |
| `CIContext`를 사진마다 만듦 | Low | kept | 사진은 한 장씩 찍어 부담이 작음 | 7 |
| 셔터를 빠르게 두 번 누르면 앞 사진이 큐에 못 들어가고 사라짐 | Medium | fixed | 화면은 사진을 받는 동안, 모델은 처리하는 동안 셔터를 막음 | 8 |
| 확정 중 디스크 쓰기가 실패하면 카드를 지우고 닫아 사진이 말없이 사라짐 | Medium | fixed | 실패하면 카드와 "사진을 저장하지 못했어요"를 남기고 닫지 않음. 썸네일은 시간을 다시 잼 | 8 |
| V28의 보관함 호출 0번은 모델이 보관함을 부르지 않아 늘 통과함 | Medium | kept | Info.plist 키 부재가 실제 판정. 보관함 쓰기 코드가 앱에 없음 | 8 |
| 촬영 화면이 떠 있을 때 한도 알림이 S06으로 가는 분기를 보는 테스트 없음 | Medium | kept | V35는 S05만 요구. App-only | 8 |
| S05 불러오기 전이면 사진 수 0으로 보고 한도를 못 막음 | Low | kept | 촬영 버튼은 세션을 불러온 뒤에만 켜짐. 서버 409가 막음 | 8 |
| 미리 보기 문서 인식 알림 자리를 메인과 카메라 큐가 함께 만짐 | Low | fixed | 카메라 큐에서만 바꿈 | 8 |
| 확정 실패 때 `takeShotOrder`로 꺼낸 자리가 비어 남음 | Low | kept | 자리는 겹치지만 않으면 됨(spec) | 8 |
| 설정에서 권한을 바꾸고 돌아와도 거절 화면이 남음 | Low | kept | spec에 없음. 촬영을 닫았다 열면 다시 봄 | 8 |
| 다시 부르기가 실패하면 시각을 갱신하지 않아 250ms마다 요청 | High | fixed | 실패해도 지난 시도 시각을 적어 `pollAfterMs` 뒤에 다시 | 9 |
| 서버 `pollAfterMs`가 아주 작아도 앱 하한이 없음 | Medium | kept | 간격은 서버 정책 값. 뷰 틱(250ms)보다 자주 부르지 않음 | 9 |
| 썸네일이 원본 전체를 풀어 메모리를 씀 | Medium | fixed | `CGImageSourceCreateThumbnailAtIndex`로 줄여 품 | 9 |
| 화면이 열린 동안 업로드가 끝나도 "올리는 중" 띠와 마치기가 그대로 | Medium | fixed | 다시 부르기 틱마다 이 세션 큐를 다시 셈 | 9 |
| 쪽수 고치기 실패 문구를 그리지 않음 | Medium | fixed | 아래 버튼 위에 그림 | 9 |
| 표시·추천·저장 고르기 값의 기본 출력에 문장 본문이 담김 | Low | fixed | `description`에서 뺌 | 9 |
| 다시 나타난 화면에서 다시 부르기가 멈춘 채 | Low | fixed | 나타날 때마다 보이는 상태로 둠 | 9 |
| 다시 해 보기가 불러오는 중이면 로딩에서 멈춤 | Low | fixed | 불러오는 중이면 무시 | 9 |
| 원본 보기 실패 안내 없음 | Low | kept | 메뉴를 다시 누르면 다시 받음 | 9 |
| 나눈 뒤 탭하거나 다시 나눈 다음 합치면 겹치는 범위가 남음 | High | fixed | 합치기는 원래 범위와 겹치는 조각을 모두 빼고, 겹치는 나눈 기록도 버림 | 10 |
| 나눈 조각의 체크를 풀면 그 줄이 사라져 다시 켤 수 없음 | Medium | fixed | 이 사진에서 생긴 조각을 줄로 남김(사진을 떠나면 비움) | 10 |
| 2문장 나누기가 문장을 못 받아도 나눠 빈 줄이 생김 | Medium | fixed | 문장을 받은 뒤에만 나눔 | 10 |
| 선택과 겹치는 추천 줄을 켜면 반응 없음 | Low | kept | 겹치는 묶음은 줄로 보이지 않아 닿지 않음 | 10 |
| 길이를 Character로 셈. 서버가 다르게 세면 이모지에서 어긋날 수 있음 | Low | kept | 서버가 거절하면 422 → 다시 불러옴(단위 11) | 10 |
| 저장하는 동안 바꾼 고르기를 성공 뒤 옛 값으로 덮어씀 | Medium | fixed | 건너뛰기만 보낸 값을 남기고, 나머지는 지금 고르기를 그대로 둠 | 11 |
| 건너뛴 사진을 다시 골라도 `skipped: true`로 저장 | Medium | fixed | 고르기를 바꾸면 건너뛰기를 풂 | 11 |
| 409·422 뒤 다시 불러왔을 때 옛 문구로 "저장하지 않고 닫기"가 뜸 | Low | fixed | 저장 실패일 때만 보임 | 11 |
| 마치기 409 뒤 같은 키로 다시 보냄 | Medium | kept | spec은 200에서만 키를 지움. 서버가 실패 응답을 키에 묶지 않음(Idempotency는 성공 응답 재생) | 11 |
| 큐가 없거나 세션 파일을 쓸 수 없으면 누를 때마다 새 키 | Medium | kept | 로그인 상태에서는 큐가 늘 있음. 쓸 수 없는 것은 첫 잠금 해제 전뿐 | 11 |
| 409·422 저장 거절 뒤 문구 없이 다시 불러오기만 함 | Low | kept | spec대로. 다시 불러온 화면이 바뀐 상태를 보임 | 11 |
| 등록 뒤 옛 `low_ocr` 사진과 "다시 찍기"가 다시 보여 같은 자리를 또 찍거나 PUT함 | Medium | fixed | 옛 사진이 목록에 있는 동안 자리를 유지하고, 올라가면 목록을 한 번 다시 받음 | 12 |
| 늦게 끝난 큐 다시 세기가 새 값을 덮어씀 | Low | fixed | 세대 번호로 낡은 결과를 버림 | 12 |
| 저장·마치기 중이거나 이미 바뀌는 자리에서 다시 찍기 | Low | fixed | `retake()` 가드 | 12 |
| `fullScreenCover` setter가 비어 시스템이 닫으면 상태가 어긋날 수 있음 | Low | kept | `CaptureView`는 늘 `close()`로 닫음. 스와이프로 닫지 못하는 전체 화면 | 12 |
| 큐 없는 모델에서 찍은 사진이 조용히 사라짐 | Low | kept | 테스트 기본값에서만 생김. `SessionFlowView`는 큐를 넘김 | 12 |
| iOS `appConfig()`를 원시 JSON으로 바꾼 것을 보는 새 테스트 없음 | Low | kept | 있던 패키지 테스트(IOS-17 V4, MY-05 V62, MY-08 V17)가 같은 경로를 지나 통과함 | 1 |

## Not tested
- 12: 등록 이후(`registered`·`put`·`uploaded`) 자리 유지와 다시 받기, 같은 사진 연달아 다시 찍기, `failed` 사진 다시 찍기, 썸네일 시간 확정 경로, 뷰(버튼 노출, "올리는 중", 썸네일 교체, `CaptureView` 띄우기)
- 1: 다른 프로파일 yml이 기본 0.3을 덮어쓰는 경우, `@Positive`로 0 이하에서 기동 실패
- 2: V4 대조군의 연결 실패 문구, 404 뒤 다시 받은 목록이 줄에 반영되는지, 시트의 상대 날짜·다음 쪽·요청 중 꺼짐(뷰), `fullScreenCover` 연결과 앱의 `SessionStartAPI` 배선
- 11: 저장 5xx, 닫기의 409 `SESSION_CLOSED`, 마치기 안 저장 실패, 마치기 5xx·`INVALID_STATE`·`SESSION_CLOSED`, `previous()` 저장, 건너뛴 뒤 다시 고르기, 뷰 연결
- 10: 나누기 시트와 "나눴어요/다시 합치기" 노출, 다른 문장 펼치기·접기와 받기 실패 문구, 직접 입력 시트, 설정 없음, 나눈 뒤 끄기·탭·다시 나누기 뒤 합치기
- 9: 다시 부르기 실패 뒤 간격, 틱마다 큐 다시 세기, 쪽수 고치기 실패 문구, `ReviewView` 그리기(띠, 큰 카드와 칸, 다시 해 보기), `.review` 연결과 앱 주입, 모르는 상태 값
- 8: 실제 카메라(`CameraController`), 미리 보기 테두리와 "페이지를 찾았어요", 권한 `notDetermined`·`restricted`, 흐림 카드 닫기, 진행 막대, 전처리·저장 실패 문구, 촬영 화면 위 한도 알림, 실제 `NWPathMonitor`
- 7: 실제 Vision 문서 인식(`VisionDocumentDetector`), EXIF 방향 5~8, 흐림 점수 경계값 근처, 모서리 하한 거절
- 6: S05 닫기·뒤로 버튼 없음(V18 모양), 1초마다 다시 그리기, `SessionFlowView`·`LibraryView` 연결(닫으면 서재 다시 부르기, 404 문구), 앞으로 옴 연결, 세션 json 읽기 실패, 들어올 때 불러오기 실패 뒤 다시 해 보기
- 5: 날수와 크기가 한 번에 걸리는 경우, `removeAll()` 뒤 다시 넣기, 로그아웃 중 도는 단계, `.loggedOut` 직후 다시 로그인 경주, 설정이 없거나 한쪽만 있을 때
- 4: 실제 `BackgroundURLSessionUploader`(작업 이름, `isUploading`, 끝 알림 순서), 앞으로 옴·연결 복구·사용자 바뀜 연결, 못 읽은 `meta.json` 다시 읽기, 폴더 안 남은 임시 파일 지우기, `meta.json` 쓰기 실패, 사진 폴더·사용자 폴더의 보호 속성
- 3: 시트 안 409 `SESSION_ALREADY_OPEN`, 보통 모드의 "그 책으로 독서 시작", 시작 실패 뒤 서재 문구, `unknown` 이어서 하기 줄, 뷰 버튼 연결(`openPending`, `startDuplicate`)
- 1: openapi의 `blurWarnBelow`가 `required`에 없다는 것, iOS `AppConfig.blurWarnBelow` 디코딩
