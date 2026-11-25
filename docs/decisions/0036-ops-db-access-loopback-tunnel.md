# 0036. 운영 DB 조회는 루프백 포트 + Tailscale SSH 터널 + 읽기 전용 역할로 한다

- 상태: 채택
- 날짜: 2026-11-18

## 맥락

- 운영 postgres는 compose 안쪽 망에만 있고 호스트에 묶은 포트가 없다. 조회는 맥북 셸의 `docker compose exec postgres psql`뿐이다.
- 실기기 QA(SEO-74)부터 작업 큐, 실패한 분석, 한 사용자의 기록을 자주 본다. 표를 오가며 보려면 DataGrip 같은 GUI가 빠르다.
- 맥북은 들어오는 연결을 막고, 원격 접속은 Tailscale SSH로만 한다(ADR 0035).

## 결정

- postgres를 맥북 루프백 `127.0.0.1:5432`에만 묶는다(`ops/compose.yml` `ports:`).
- 사람은 Tailscale SSH 터널(`ssh -N -L 15432:localhost:5432`)로 닿는다. DataGrip은 개발 Mac의 `localhost:15432`에 붙는다.
- 조회는 읽기 전용 역할 `chaekmeokja_readonly`로 한다(`pg_read_all_data`, 기본 read only 트랜잭션). 앱 계정으로 붙지 않는다.

## 근거

| 후보 | 새로 생기는 위험 | 판단 |
| --- | --- | --- |
| **루프백 + SSH 터널** (고름) | 거의 없다. 이미 맥북 셸에 들어올 수 있는 사람만 닿는다 | 고름 |
| Tailscale 주소에 직접 묶기 | tailnet의 모든 기기가 5432에 닿는다. colima VM에서 Tailscale 주소로 묶는 설정도 따로 필요하다 | 뺀다 |
| Cloudflare Tunnel(TCP) + Access | 공개 이름이 생긴다. 쓰는 기기마다 cloudflared가 필요하다 | 뺀다 |
| 공유기 포트 열기 | 공인 IP에 DB 입구가 생긴다 | 뺀다 |
| 지금처럼 셸의 psql만 | 없다 | GUI가 필요할 때 불편하다 |

- 2026-11-18에 Tailscale SSH가 `-L` 포트 포워딩을 받는 것을 확인했다(맥북 루프백의 시험 HTTP 서버에 개발 Mac에서 닿음).
- `pg_read_all_data`(PostgreSQL 14+)는 Flyway가 나중에 만드는 표도 따로 GRANT 없이 읽게 한다.

## 대가와 재검토 조건

- 맥북 안의 다른 프로세스도 루프백 5432에 닿는다. 비밀번호가 있어야 붙는다.
- 사용자 문장이 개발 Mac 화면과 DataGrip 캐시에 남는다. 결과를 내보내거나 공유하지 않는다.
- 사용자 수가 늘어 운영자 조회 자체를 줄여야 하면, 조회를 집계 뷰로 좁히거나 이 역할을 없앤다.
- Lightsail로 옮기면(ADR 0033 2단계) 같은 방식을 쓰고, Lightsail 방화벽에 5432를 열지 않는다.
