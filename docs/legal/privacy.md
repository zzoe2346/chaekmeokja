# 책먹자 개인정보 처리방침

- 시행일: YYYY-MM-DD
- 이 글은 운영자가 직접 쓴 것이고 법률 자문을 받은 글이 아닙니다. 잘못된 곳을 알려 주시면 고치겠습니다.

책먹자(이하 "앱")는 책 사진에서 표시한 문장을 뽑아 정리하고, 해보기 제안과 복습으로 이어 주는 iOS 앱입니다. 앱을 운영하는 책먹자 운영자(이하 "운영자")는 「개인정보 보호법」에 따라 이용자의 개인정보를 아래와 같이 처리합니다.

## 1. 모으는 개인정보와 목적

| 항목 | 언제 | 목적 |
| --- | --- | --- |
| 애플 로그인 식별자, 애플이 알려 주는 이메일(가린 주소일 수 있음) | 가입할 때 | 로그인, 계정 구분, 문의 답변 |
| 책 정보(제목, 저자, 표지), 책 사진, 사진에서 뽑은 문장과 고친 문장, 남긴 해보기, 복습 기록 | 앱을 쓸 때 | 문장 정리, 추천 문장, 연관 있는 문장, 해보기 제안, 복습 |
| 알림 설정, 시간대, 기기 푸시 토큰, 앱 버전 | 알림을 켤 때, 앱을 열 때 | 오늘의 복습 알림, 앱 업데이트 안내 |
| 이용 기록(어떤 화면과 기능을 썼는지. 문장 본문은 남기지 않음), 계정 삭제 사유(고른 경우) | 앱을 쓸 때, 계정을 지울 때 | 서비스 개선 |

- 이 정보는 서비스를 제공하는 계약을 이행하는 데 필요해 모읍니다(「개인정보 보호법」 제15조 제1항 제4호).
- 만 14세 미만은 가입할 수 없습니다. 가입할 때 만 14세 이상인지 확인합니다.
- 책 사진은 앱 전용 공간에만 저장하고 사진 앱에는 저장하지 않습니다.

## 2. 보유 기간과 파기

- 원본 사진: 계정이 있는 동안 보관합니다. 책을 지우면 그 책의 사진도 함께 지우고, 사진을 다시 찍으면 바뀐 사진을 지웁니다.
- 그 밖의 정보: 계정이 있는 동안 보관합니다. 이용자가 지운 문장과 해보기는 바로 보이지 않게 합니다.
- 계정을 지우면 바로 로그인이 끊기고, 7일 안에 모든 정보를 완전히 지웁니다. 지운 정보는 되살릴 수 없습니다.
- 법에 따라 따로 보관해야 하는 정보는 없습니다.

<a id="ai"></a>

## 3. 처리위탁과 국외 이전 (AI 처리, 사진 저장)

앱은 추천 문장, 연관 있는 문장, 해보기, 복습 알림을 만들고, 사진을 저장하고, 앱의 요청을 서버로 전달하려고 아래 업체에 정보를 보냅니다. 서비스 제공을 위한 처리위탁이며(「개인정보 보호법」 제26조), 업체가 모두 국외에 있어 처리방침에 공개하는 방법으로 국외 이전합니다(같은 법 제28조의8 제1항 제3호). 가입 화면의 "AI 처리에 동의해요"는 이 내용을 미리 알리고 허락을 받는 자리입니다.

- 서버, 데이터베이스, 분석 프로그램은 운영자가 직접 관리하는 컴퓨터(대한민국)에서 돌아갑니다. 이 부분은 위탁이 아닙니다.

**사진 파일, 이메일, 이름, 사용자 ID, 책 제목은 AI 업체에 보내지 않습니다.**

### Anthropic (문장 분석과 해보기 제안)

| 항목 | 내용 |
| --- | --- |
| 받는 자 | Anthropic PBC ([처리방침](https://www.anthropic.com/legal/privacy)) |
| 나라 | 미국에 저장합니다. 처리는 미국, 유럽, 아시아, 호주에서 될 수 있습니다 |
| 보내는 것 | 사진에서 뽑은 문장 글자, 고칠 문장과 그 앞뒤 문장, 이미 남긴 해보기 글 |
| 목적 | 페이지의 핵심 문장 고르기, 문장 오타 고치기, 해보기 제안 |
| 시기·방법 | 사진을 분석할 때, 문장을 고칠 때, 해보기를 만들 때. 암호화된 통신(HTTPS)으로 보냅니다 |
| 보유 기간 | 받은 날부터 30일 안에 지웁니다. 업체의 이용 정책을 어긴 것으로 표시된 요청은 최대 2년 보관될 수 있습니다. 보낸 정보는 AI 학습에 쓰이지 않습니다 |
| 거부 방법 | 아래 "거부 방법과 결과" |

### Voyage AI (연관 있는 문장 찾기)

| 항목 | 내용 |
| --- | --- |
| 받는 자 | Voyage AI Innovations, Inc. (2025년 MongoDB가 인수, legal@voyageai.com, [처리방침](https://www.voyageai.com/privacy)) |
| 나라 | 미국 |
| 보내는 것 | 문장 글자(고친 글이 있으면 고친 글) |
| 목적 | 뜻이 가까운 문장을 찾기 위한 수치(임베딩) 만들기 |
| 시기·방법 | 문장을 저장하거나 고칠 때. 암호화된 통신(HTTPS)으로 보냅니다 |
| 보유 기간 | 처리한 뒤 바로 지웁니다. 보낸 정보는 AI 학습에 쓰이지 않습니다 |
| 거부 방법 | 아래 "거부 방법과 결과" |

### Apple (복습 알림)

| 항목 | 내용 |
| --- | --- |
| 받는 자 | Apple Inc. (Apple Push Notification service, [처리방침](https://www.apple.com/legal/privacy/)) |
| 나라 | 미국 |
| 보내는 것 | 기기 푸시 토큰, 알림에 보이는 문장 앞부분(설정에서 미리보기를 숨기면 보내지 않음), 알림을 눌렀을 때 열 복습의 번호(사람을 알아볼 수 없는 값) |
| 목적 | 오늘의 복습 알림 |
| 시기·방법 | 이용자가 정한 복습 시각에 하루 한 번. 암호화된 통신(HTTPS)으로 보냅니다 |
| 보유 기간 | 기기가 꺼져 있으면 알림을 최대 30일, 앱마다 가장 최근 1건만 보관했다가 전달합니다 |
| 거부 방법 | 설정에서 복습 알림을 끄거나 미리보기를 숨깁니다. 알림만 오지 않고 다른 기능은 그대로입니다 |

### Cloudflare (사진 저장과 요청 전달)

| 항목 | 내용 |
| --- | --- |
| 받는 자 | Cloudflare, Inc. (privacyquestions@cloudflare.com, [처리방침](https://www.cloudflare.com/privacypolicy/)) |
| 나라 | 미국 회사입니다. 사진과 백업은 아시아·태평양 지역의 데이터센터에 두도록 지정했지만, 업체가 이 지역을 보장하지 않아 저장 나라를 특정할 수 없습니다. 앱의 요청은 이용자와 가까운 Cloudflare 데이터센터(대한민국 포함 여러 나라)를 거칩니다 |
| 보내는 것 | 책 사진 원본, 데이터베이스 백업(운영자가 암호화해 올려 업체는 내용을 볼 수 없음), 앱과 서버가 주고받는 요청과 응답(문장 글자, 접근 토큰, IP 주소 포함) |
| 목적 | 사진 저장(Cloudflare R2), 백업 보관, 앱의 요청을 서버로 안전하게 전달(Cloudflare Tunnel) |
| 시기·방법 | 사진을 올리거나 볼 때, 하루 한 번 백업할 때, 앱이 서버와 통신할 때마다. 암호화된 통신(HTTPS)으로 보냅니다 |
| 보유 기간 | 사진은 위 2의 원본 사진 기간과 같습니다. 백업은 7일이 지나면 지웁니다. 요청과 응답은 전달만 하고 내용을 보관하지 않습니다. 업체 계약이 끝나면 업체가 남은 정보를 지웁니다 |
| 거부 방법 | 아래 "거부 방법과 결과" |

### 거부 방법과 결과

- AI 처리는 앱의 핵심 기능이라, 동의하지 않으면 가입할 수 없습니다. 지금은 AI 없이 쓰는 방법이 없습니다.
- Cloudflare를 거치지 않고는 앱이 서버와 통신할 수 없어, 이 처리도 거부하면 앱을 쓸 수 없습니다.
- 동의를 거두려면 설정 › 계정 지우기를 하거나 아래 이메일로 알려 주세요. 계정을 지우면 7일 안에 모든 정보를 지웁니다.

### 확인한 자료 (YYYY-MM-DD 기준)

- Anthropic: [보관 기간](https://privacy.claude.com/en/articles/7996866-how-long-do-you-store-my-organization-s-data), [학습](https://privacy.claude.com/en/articles/7996868-is-my-data-used-for-model-training), [서버 위치](https://privacy.claude.com/en/articles/7996890-where-are-your-servers-located-do-you-host-your-models-on-eu-servers), [Commercial Terms](https://www.anthropic.com/legal/commercial-terms)
- Voyage AI: [Terms of Service](https://www.voyageai.com/tos), [Privacy Policy](https://www.voyageai.com/privacy), [FAQ](https://docs.voyageai.com/docs/faq)
- Apple: [Sending notification requests to APNs](https://developer.apple.com/documentation/usernotifications/sending-notification-requests-to-apns)
- Cloudflare: [Privacy Policy](https://www.cloudflare.com/privacypolicy/), [Customer DPA](https://www.cloudflare.com/cloudflare-customer-dpa/), [R2 데이터 위치](https://developers.cloudflare.com/r2/reference/data-location/), [Tunnel](https://developers.cloudflare.com/tunnel/)

### Summary in English

- Chaekmeokja sends only the text of sentences extracted from your book photos (never the photo, your email, name, user ID or book title) to outside AI services. Photos are stored with Cloudflare.
- Recipients: Anthropic PBC (USA; may be processed in the US, Europe, Asia or Australia) for picking key sentences, fixing typos and suggesting actions; Voyage AI Innovations, Inc. (USA) for finding related sentences; Apple Inc. (USA, APNs) for daily review notifications; Cloudflare, Inc. (USA; Asia-Pacific storage requested but not guaranteed) for storing photos and encrypted backups (R2) and relaying app traffic to the server (Tunnel).
- The server and database run on a computer the operator manages in Korea.
- Anthropic deletes API data within 30 days and Voyage AI deletes it right after processing; neither uses it for training.
- AI processing is required to use the app. You can withdraw by deleting your account (all data is erased within 7 days) or by emailing chaekmeokja@gmail.com.

## 4. 제3자 제공

운영자는 이용자의 개인정보를 제3자에게 제공하지 않습니다. 위 3의 처리위탁만 있습니다.

## 5. 이용자의 권리와 행사 방법

- 앱에서 직접 할 수 있는 것: 문장 고치기와 지우기, 해보기 지우기, 책 지우기, 복습 알림 끄기, 계정 지우기.
- 그 밖에 개인정보 열람, 정정, 삭제, 처리정지를 원하시면 아래 이메일로 알려 주세요. 10일 안에 답하겠습니다.

## 6. 안전하게 지키는 방법

- 앱과 서버 사이, 서버와 업체 사이는 모두 암호화된 통신(HTTPS)을 씁니다. 앱과 서버 사이는 Cloudflare를 거칩니다(위 3).
- 서버는 인터넷에 직접 열지 않고, 사진은 공개 주소 없이 짧게 만료되는 주소로만 올리고 봅니다.
- 로그인은 애플 로그인과 짧게 만료되는 접근 토큰으로 합니다.
- 운영 기록(로그)에 문장 본문, 토큰, 이메일을 남기지 않습니다.

## 7. 개인정보 보호책임자

- 책먹자 운영자
- 이메일: chaekmeokja@gmail.com

개인정보 침해에 대한 신고와 상담은 아래 기관에도 할 수 있습니다.

- 개인정보침해신고센터: privacy.kisa.or.kr, 국번 없이 118
- 개인정보분쟁조정위원회: www.kopico.go.kr, 1833-6972

## 8. 처리방침 변경

이 처리방침을 바꾸면 바뀐 내용과 시행일을 이 페이지에 알립니다.
