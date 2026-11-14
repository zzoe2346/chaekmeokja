# 0033. 처음에는 집 맥북 한 대에서 운영하고, 조건이 차면 Lightsail 서울로 옮긴다

- 상태: 채택
- 날짜: 2026-11-15
- Linear: SEO-42

## 맥락

- 서버, PostgreSQL(pgvector, 작업 큐), 워커, 사진 저장소가 로컬 Docker에서만 돈다. 출시 인프라 이슈(SEO-65, 66, 68, 69, 92)가 이 결정을 기다린다.
- 운영자는 한 명이다. 사람이 정한 조건(2026-11-15 대화):
  - 월 비용은 $25 이하가 좋고, 잘 돌아가려면 $50까지 쓴다.
  - 백업, OS 패치, 디스크 관리는 AI와 함께 직접 한다.
  - 국외 리전도 된다(처리방침에 국외 이전으로 공개).
  - 집에 남는 MacBook Air M1(메모리 8GB)이 있다.
  - 집은 원룸이다. 인터넷은 월세에 포함되어 있고 회선 계약자는 집주인이다. 공유기는 운영자가 관리하지 않는다.
- 자원: 워커는 OCR을 하지 않아(ADR 0032) Linux·macOS 어디서든 돌고 GPU가 필요 없다. 서버·워커·DB를 합쳐 메모리 2~4GB면 된다고 본다(추정).

## 결정

- **1단계(지금)**: 집 MacBook Air M1 한 대에서 운영한다.
  - 서버·워커·PostgreSQL(pgvector)을 Docker Compose로 돌린다. DB는 맥북 밖에 열지 않는다.
  - API는 Cloudflare Tunnel로 `chaekmeokja-api.jeongseonghun.com`에 공개한다. 공유기 포트를 열지 않는다.
  - 사진은 Cloudflare R2(위치 힌트 `apac`)에 둔다. 앱은 presigned URL로 R2에 바로 올린다.
  - DB는 매일 pg_dump를 암호화해 R2에 올리고, 외장 디스크 Time Machine을 함께 쓴다. 한 달에 한 번 복구를 시험한다.
- **2단계(옮김)**: 아래 중 하나가 되면 AWS Lightsail 서울(2~4GB)로 옮긴다. 사진은 R2에 그대로 둔다.
  - 바깥 감시 기준 10분 넘는 장애가 한 달에 2번 이상, 또는 한 달 장애 합계 7시간 이상(가용성 99% 아래)
  - 주간 활성 사용자 100명 이상
  - 유료 기능이나 결제를 넣을 때
  - 맥북 하드웨어 이상(배터리 부풂, 디스크 경고)
  - 통신사(SK브로드밴드)나 집주인에게서 서버 운영이나 트래픽에 대한 연락이 올 때(약관 시정 요구, 제17조⑤ 포함). 통지는 계약자인 집주인에게 가므로 7일 여유를 기대하지 않고 바로 옮긴다
- 옮기기 쉽게, 처음부터 Compose·환경 변수·백업 방식을 Lightsail에서도 그대로 쓰도록 만든다. 이미지는 arm64와 amd64를 모두 만든다. 옮기는 일은 pg_dump 복원과 Tunnel·DNS 전환이다.
- 법(SEO-92): 1단계의 수탁자는 Cloudflare(미국)다. Tunnel이 Cloudflare에서 TLS를 풀어 API 요청이 Cloudflare를 지나고, R2에 사진과 DB 백업이 있다. 처리방침에 위탁과 국외 이전(28조의8①3호)으로 적는다. 서버·DB는 운영자가 직접 처리해 위탁이 아니다. 2단계에서 AWS(서울 리전)를 더한다.

## 근거

가격은 2026-11-15 공식 페이지 기준이다.

| 후보 | 월 비용 | 장점 | 단점 |
| --- | --- | --- | --- |
| **맥북 단독 → Lightsail** (고름) | 1단계 약 $0~1, 2단계 약 $14~30 | 지금 돈이 들지 않는다. 메모리 8GB로 넉넉하다. 같은 구성으로 옮긴다 | 집 회선·전원이 장애 지점이다. 운영자가 보안을 직접 지킨다 |
| Lightsail 서울 4GB 한 대 | 약 $26~30 | 부품이 가장 적다. 국내 리전 | 처음부터 돈이 든다 |
| Lightsail 2GB + Supabase 서울 DB | 약 $37~41 | DB 매일 백업 7일 보관을 업체가 한다 | 업체가 두 곳이다 |
| Lightsail 2GB + 맥북 워커 | 약 $14 | 싸다 | DB를 네트워크에 열어야 한다. 집과 클라우드 둘 다 장애 지점이다 |
| Fly.io 도쿄 + R2 | $50 이상 | 운영이 가장 적다 | Managed Postgres만 $38이다 |
| 네이버 클라우드 | 85,120원 이상(Standard-g2 2vCPU/8GB) | 국내 업체 | 예산을 넘는다 |

- Lightsail 관리형 DB($15~)는 pgvector를 지원한다는 근거를 찾지 못해 뺐다.
- Oracle 무료는 춘천 리전에서 A1을 만들 수 없고 무료 계정이 회수될 위험이 있어 뺐다.

출처(2026-11-15 확인):

- [Lightsail 가격](https://aws.amazon.com/lightsail/pricing/): 인스턴스 $5(0.5GB)·$7(1GB)·$12(2GB)·$24(4GB), 관리형 DB $15~, 버킷 $1~, 스냅샷 $0.05/GB
- [Cloudflare R2 가격](https://developers.cloudflare.com/r2/pricing/): 10GB·Class A 100만·Class B 1,000만 무료, 이후 $0.015/GB, 내보내기 무료. [위치 힌트](https://developers.cloudflare.com/r2/reference/data-location/)는 최선 노력이고 한국 지정은 없다
- [Cloudflare Tunnel macOS 서비스](https://developers.cloudflare.com/cloudflare-one/connections/connect-apps/install-and-setup/tunnel-guide/local/as-a-service/macos)
- [Fly.io 가격](https://fly.io/pricing), [Fly Managed Postgres](https://docs.fly.io/mpg)
- [Supabase 백업](https://supabase.com/docs/guides/platform/backups)
- [네이버 클라우드 Server 요금](https://www.ncloud.com/product/compute/server)
- [Oracle Always Free](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm)

## 1단계의 위험과 막는 법

| 위험 | 막는 법 | 남는 것 |
| --- | --- | --- |
| 정전 | 맥북은 배터리로 돈다. 공유기는 건물 것이라 UPS를 둘 수 없다 | 공유기가 꺼지면 멈춤 |
| 공유기를 운영자가 관리하지 않음 | 들어오는 포트가 필요 없는 Tunnel을 쓴다. 집주인이 공유기를 바꾸거나 다시 켜도 Tunnel이 다시 연결한다 | 공유기가 꺼진 동안 멈춤 |
| 집 인터넷 장애 | Tunnel이 다시 연결한다. 바깥 감시가 알림을 보낸다(SEO-69) | 회선 복구까지 멈춤 |
| 재부팅 | 자동 업데이트를 끄고 직접 한다. 계획한 재시작은 `fdesetup authrestart`. 서비스는 로그인 없이 다시 뜨게 한다 | FileVault 때문에 예기치 않은 재부팅 뒤에는 사람이 잠금을 풀어야 한다 |
| DB 유실 | 매일 암호화 dump를 R2에, Time Machine, 월 1회 복구 시험 | 최대 하루 치 |
| 배터리 부풂 | 충전 상한 도구로 80% 안팎에 묶는다. 통풍되는 곳에 둔다 | 몇 년 뒤 교체 |
| 집 네트워크 보안 | 포트를 열지 않는다. DB는 localhost에만. 운영 전용 계정, FileVault, 방화벽, 게스트망 분리 | 기기 자체가 털리는 경우 |
| App Store 심사 중 장애 | 심사 기간에는 알림을 꼭 본다 | 작음 |
| 통신사 약관 위반 | 아래 "통신사 약관". 시정 요구를 받으면 7일 안에 Lightsail로 옮긴다 | 시정 요구 뒤 옮기는 동안의 부담 |

## 통신사 약관 (2026-11-15 확인)

- 회선은 SK브로드밴드 가정용 인터넷이다(옛 티브로드 망). 2026-11-15 공인 IP의 whois(KISA, APNIC)로 확인했다.
- SK브로드밴드 [초고속인터넷 이용약관 2026.11(제277차)](https://www.bworld.co.kr/footer/terms.do?menu_id=F01010000) "인터넷서비스" 탭에 아래 조항이 있다.
  - 제9조④2호: 승인 없이 서버(Web/FTP/Mail/뉴스/게임 등)를 설치해 본인 또는 제3자에게 서비스를 제공하여 "사업용, 상업용 등의 목적"으로 이용하면 안 된다. ⑤: 이것으로 직권해약되면 부가금을 물릴 수 있다.
  - 제11조: 수익을 목적으로 타인에게 다시 제공하려면 승낙을 받아야 한다.
  - 제31조②3호: 유동 IP 대역에서 인터넷 서버를 운영하면 정보 전송을 거부할 수 있다.
  - 제17조⑤~⑦: 9조④ 위반이면 먼저 시정을 요구하고, 7일 안에 시정하지 않으면 속도·접속 제한을 한다. 바로 끊지 않는다. 제한 뒤 1월 넘게 계속되면 해지할 수 있다.
- KT 약관(2025.5, 제15조①5호·제10조의2)도 거의 같다. 통신 3사가 비슷하다고 본다.
- 책먹자는 무료이고 수익이 없다. 그래도 "사업용, 상업용 등"에 들어갈 여지가 있다. 위반 위험은 있다.
- 개인 홈서버를 통신사가 제재한 사례는 찾지 못했다(2026-11-15 검색). 찾은 것은 DDoS로 건물 회선이 끊긴 경험담, 특정 P2P 서비스 IP 차단, 포트 차단 경험담뿐이다.
- 회선 계약자는 집주인이다. 그래서 시정 요구는 집주인이 받고, 속도 제한·해지·부가금(제9조⑤)도 집주인 회선에 걸린다. 건물이 한 회선이면 이웃도 영향을 받는다.
- 이 때문에 대화에서 "처음부터 Lightsail 서울"(월 약 $14~30)을 다시 권했다.
- 그래도 맥북으로 시작한다. 사람의 판단(2026-11-15): 사업처럼 운영하지 않고, 사용자가 많이 올 예정이 아니다. Tunnel은 들어오는 포트를 열지 않고 Cloudflare로 나가는 HTTPS만 쓴다.
- 대신 통신사나 집주인에게서 연락이 오면 바로 옮긴다. 옮기는 절차를 하루 안에 끝나게 미리 만들어 둔다.

## 대가와 재검토 조건

- 1단계에는 가용성 약속이 없다. 집 장애가 곧 서비스 장애다.
- 개인정보 안전성 확보조치(접근통제, 암호화, 접속기록)를 업체가 아닌 운영자가 직접 한다.
- `jeongseonghun.com`의 DNS는 지금 가비아 네임서버에 있다(2026-11-15 `dig NS`). Tunnel에 이름을 붙이려면 가비아에서 네임서버를 Cloudflare로 바꿔야 한다. 등록 업체는 가비아로 둔다. Vercel 레코드(루트 A, `www` CNAME)는 Cloudflare에 다시 만든다.
- 2단계 Lightsail에서는 PostgreSQL을 인스턴스 안 Docker로 돌린다. Lightsail 관리형 DB의 pgvector 지원은 문서에서 확인하지 못했으므로 쓰지 않는다.
- 위 "2단계" 조건 중 하나가 되면 옮기는 일을 Linear 이슈로 연다.
