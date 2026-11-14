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
  - 가정용 인터넷 약관이 서버 운영을 막는다고 확인될 때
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
| 정전 | 맥북은 배터리로 돈다. 공유기·모뎀에 소형 UPS | 긴 정전 |
| 집 인터넷 장애 | Tunnel이 다시 연결한다. 바깥 감시가 알림을 보낸다(SEO-69) | 회선 복구까지 멈춤 |
| 재부팅 | 자동 업데이트를 끄고 직접 한다. 계획한 재시작은 `fdesetup authrestart`. 서비스는 로그인 없이 다시 뜨게 한다 | FileVault 때문에 예기치 않은 재부팅 뒤에는 사람이 잠금을 풀어야 한다 |
| DB 유실 | 매일 암호화 dump를 R2에, Time Machine, 월 1회 복구 시험 | 최대 하루 치 |
| 배터리 부풂 | 충전 상한 도구로 80% 안팎에 묶는다. 통풍되는 곳에 둔다 | 몇 년 뒤 교체 |
| 집 네트워크 보안 | 포트를 열지 않는다. DB는 localhost에만. 운영 전용 계정, FileVault, 방화벽, 게스트망 분리 | 기기 자체가 털리는 경우 |
| App Store 심사 중 장애 | 심사 기간에는 알림을 꼭 본다 | 작음 |

## 대가와 재검토 조건

- 1단계에는 가용성 약속이 없다. 집 장애가 곧 서비스 장애다.
- 개인정보 안전성 확보조치(접근통제, 암호화, 접속기록)를 업체가 아닌 운영자가 직접 한다.
- `jeongseonghun.com`의 DNS를 Cloudflare로 옮겨야 Tunnel에 이름을 붙일 수 있다. Vercel 정책 페이지는 DNS 레코드로 유지한다.
- 가정용 인터넷 약관의 서버 운영 조항은 아직 확인하지 않았다.
- 위 "2단계" 조건 중 하나가 되면 옮기는 일을 Linear 이슈로 연다.
