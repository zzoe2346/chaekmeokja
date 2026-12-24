# 운영 절차

[ADR 0033](../docs/decisions/0033-hosting-macbook-then-lightsail.md)의 1단계(집 MacBook Air M1)와 2단계(Lightsail 서울)를 띄우고 옮기는 절차다. 파일은 [`compose.yml`](compose.yml)과 [`ops/.env.example`](.env.example).

- 계정 만들기, 결제, DNS 바꾸기, 시스템 설정 바꾸기는 사람이 한다("사람이 한다" 절). 에이전트가 지킬 것은 `.claude/rules/ops.md`.
- 비밀 값 보관·옮기기는 SEO-66, 배포·Flyway 순서는 SEO-68, 로그·백업은 SEO-69에서 이어 쓴다. 지표·알림·바깥 감시는 아래 "지표와 알림"(SEO-95, #618).

## 구성

```
iOS 앱 ──HTTPS──▶ Cloudflare(chaekmeokja-api.jeongseonghun.com)
                       │ Tunnel(맥북에서 바깥으로 연 연결. 들어오는 포트 없음)
                       ▼
   ┌──── ops/compose.yml (ports: postgres의 127.0.0.1만) ────┐
   │ cloudflared ──▶ api(server):8080 ──▶ postgres:5432 ◀── worker │
   │      └──▶ grafana:3000 ──▶ prometheus ──▶ server:8081, exporter 둘 │
   └──────────────────────────────────────────────────────────┘
iOS 앱 ──presigned URL──▶ Cloudflare R2 ◀── server·worker
```

| 서비스 | 이미지 | 메모 |
| --- | --- | --- |
| `postgres` | `pgvector/pgvector:pg16` | 볼륨 `postgres-data`. 맥북 루프백 `127.0.0.1:5432`에만 묶는다. 사람의 조회는 아래 "DB 조회" |
| `server` | `server/Dockerfile` | 별칭 `api`. 뜰 때 Flyway가 스키마를 맞춘다. `AUTH_DEV_LOGIN=false`, `SPRING_PROFILES_ACTIVE=ops`를 compose가 박는다. 8080은 API와 `/healthz`, 8081은 actuator |
| `worker` | `worker/Dockerfile` | 서버가 healthy가 된 뒤 뜬다. `WORKER_VISION_FALLBACK=false`를 compose가 박는다(ADR 0032) |
| `cloudflared` | `cloudflare/cloudflared` | `TUNNEL_TOKEN`으로 붙는다. 공개 이름은 대시보드에서 정한다 |
| `prometheus`, `grafana`, `postgres-exporter`, `node-exporter` | 공식 이미지 | 지표와 알림. 아래 "지표와 알림" |

## 저장소 받기 (사람이 한다)

운영 맥북은 GitHub 배포 키(이 저장소만 읽는 SSH 키)로 받는다. Tailscale SSH 세션과 재부팅 뒤에는 키체인이 잠겨 있어 HTTPS 자격 증명(osxkeychain)으로 `git fetch`가 되지 않는다.

1. 운영 맥북 `ops` 계정에서 키를 만든다. 비밀번호 없이 만든다(사람 없이 `git pull`해야 한다).

   ```bash
   ssh-keygen -t ed25519 -N "" -C chaekmeokja-ops -f ~/.ssh/chaekmeokja_deploy
   ```

2. 개발 Mac에서 공개 키를 읽기 전용 배포 키로 올린다. `--allow-write`를 붙이지 않는다.

   ```bash
   ssh ops@chaekmeokja-ops 'cat ~/.ssh/chaekmeokja_deploy.pub' > /tmp/deploy.pub
   gh repo deploy-key add /tmp/deploy.pub --repo zzoe2346/chaekmeokja --title chaekmeokja-ops
   ```

3. GitHub 호스트 키를 `known_hosts`에 넣는다. `ssh-keyscan github.com`의 ed25519 값이 `gh api meta --jq '.ssh_keys[]'`에 있는지 대조한 뒤 넣는다.
4. 저장소를 SSH 주소로 받고 이 키만 쓰게 한다.

   ```bash
   git clone -c core.sshCommand="ssh -i ~/.ssh/chaekmeokja_deploy -o IdentitiesOnly=yes" \
     git@github.com:zzoe2346/chaekmeokja.git ~/chaekmeokja
   ```

   이미 HTTPS로 받았으면 `git remote set-url origin git@github.com:zzoe2346/chaekmeokja.git`와 `git config core.sshCommand "ssh -i ~/.ssh/chaekmeokja_deploy -o IdentitiesOnly=yes"`.
5. 확인: `git -C ~/chaekmeokja fetch`가 비밀번호 없이 된다. 키를 버릴 때는 `gh repo deploy-key list`와 `gh repo deploy-key delete <id>`.

## 띄우기

```bash
cp ops/.env.example ops/.env      # 값 채우기. 커밋하지 않는다
cd ops
./deploy.sh                       # = docker compose up -d --build, 태그는 폴더별 커밋
docker compose ps                 # server가 healthy인지
docker compose logs -f server
```

- **바뀐 서비스만 다시 뜬다**: `deploy.sh`는 `SERVER_TAG`를 `server/`를 바꾼 마지막 커밋, `WORKER_TAG`를 `worker/`를 바꾼 마지막 커밋으로 정한다. 이미지는 그 폴더만 넣어 만들므로 태그와 내용이 맞는다. Compose는 이미지 이름이나 설정이 바뀐 컨테이너만 새로 만든다.

  | 바꾼 곳 | 다시 뜨는 것 |
  | --- | --- |
  | `worker/`만 | worker |
  | `server/`만 | server(멈춘 동안 API가 수십 초 멈춘다. 무중단은 SEO-68) |
  | 둘 다 | server → healthy 뒤 worker. 새 마이그레이션이 워커보다 먼저 적용된다 |
  | `docs/` 등 | 없음 |
  | `ops/compose.yml`, `ops/.env` | 설정이 바뀐 서비스 |

- postgres와 cloudflared는 태그를 쓰지 않아 배포로 다시 뜨지 않는다. DB 데이터는 볼륨에 있어 컨테이너를 새로 만들어도 남는다.
- 맥북에서는 arm64, Lightsail에서는 amd64로 그 기계에서 빌드된다. 두 아키텍처를 한 번에 확인하려면 buildx(`brew install docker-buildx`)로 `docker buildx build --platform linux/amd64,linux/arm64 -f server/Dockerfile server`. colima의 레거시 빌더(`docker build --platform`)는 다른 아키텍처에서 실패한다.
- 서버 health는 컨테이너 안에서만 본다: `docker compose exec server bash -c 'exec 3<>/dev/tcp/127.0.0.1/8080; printf "GET /healthz HTTP/1.0\r\n\r\n" >&3; cat <&3'`. 운영 프로필은 actuator를 8081로 옮겨 8080에는 `/actuator/health`가 없다(로컬 `bootRun`은 그대로 `/actuator/health`).
- 멈추기: `docker compose stop`(볼륨은 남는다). `docker compose down -v`는 DB를 지운다. 쓰지 않는다.

## macOS Docker 런타임

| 후보 | 로그인 없이 뜨나 | 비용 | 판단 |
| --- | --- | --- | --- |
| **colima** (고름) | launchd LaunchDaemon으로 뜬다 | 무료(MIT) | 개발 Mac CI에서 이미 쓴다(아래 "CI 러너"). CLI라 설정을 글로 남기기 쉽다 |
| Docker Desktop | GUI 로그인이 필요하다 | 개인 무료 | 로그인 없이 다시 뜨지 않는다 |
| OrbStack | GUI 로그인이 필요하다 | 상용은 유료 | 같은 이유로 뺀다 |

1. 운영 계정으로 `brew install colima docker docker-compose`.
2. 처음 한 번 VM을 만든다: `colima start --vm-type vz --cpu 4 --memory 5 --disk 40`. 메모리 8GB 중 5GB를 VM에 준다(서버·워커·DB 1GB씩, 지표 약 0.8GB, 나머지 여유).
3. `colima stop` 뒤 아래 LaunchDaemon을 둔다. 로그인 전, 부팅하면 운영 계정으로 colima가 뜬다.

   `/Library/LaunchDaemons/com.chaekmeokja.colima.plist`:

   ```xml
   <?xml version="1.0" encoding="UTF-8"?>
   <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
   <plist version="1.0">
   <dict>
     <key>Label</key><string>com.chaekmeokja.colima</string>
     <key>UserName</key><string>운영계정이름</string>
     <key>ProgramArguments</key>
     <array>
       <string>/opt/homebrew/bin/colima</string>
       <string>start</string>
       <string>--foreground</string>
     </array>
     <key>EnvironmentVariables</key>
     <dict>
       <key>HOME</key><string>/Users/운영계정이름</string>
       <key>PATH</key><string>/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
     </dict>
     <key>RunAtLoad</key><true/>
     <key>KeepAlive</key><true/>
     <key>StandardOutPath</key><string>/Users/운영계정이름/Library/Logs/colima.log</string>
     <key>StandardErrorPath</key><string>/Users/운영계정이름/Library/Logs/colima.log</string>
   </dict>
   </plist>
   ```

4. `sudo chown root:wheel` 그 파일, `sudo launchctl bootstrap system /Library/LaunchDaemons/com.chaekmeokja.colima.plist`.
5. 컨테이너는 `restart: always`라 VM 안 dockerd가 뜨면 따라 뜬다. 확인: 재부팅 뒤 로그인하지 않고 몇 분 기다린 다음 다른 기기에서 `https://chaekmeokja-api.jeongseonghun.com/healthz`.

## 맥북 설정 (사람이 한다)

- **운영 전용 계정**: 개인 Apple ID·iCloud를 붙이지 않은 계정을 따로 만든다. 서비스는 이 계정으로만 돌린다. 다른 계정은 로그아웃한다.
- **FileVault**: 끈다. 켜 두면 예기치 않은 재부팅 뒤 사람이 잠금을 풀 때까지 서비스가 뜨지 않는다. 대신 기기를 도난당하면 디스크가 그대로 읽힌다(ADR 0033 "기기 도난·분실"). 시스템 설정 → 개인정보 보호 및 보안 → FileVault에서 끄거나 `sudo fdesetup disable`. 해독이 끝났는지는 `fdesetup status`.
- **잠자기 끔**:

  ```bash
  sudo pmset -a sleep 0 disksleep 0 displaysleep 5 powernap 0 standby 0 womp 0
  sudo pmset -a disablesleep 1   # 뚜껑을 닫아도 깨어 있게. 닫아 둘 때 열이 빠지는 곳에 둔다
  pmset -g                       # 확인
  ```

- **자동 업데이트 끔**: 시스템 설정 → 일반 → 소프트웨어 업데이트 → 자동 업데이트(ⓘ)에서 모두 끈다. 보안 패치는 한 달에 한 번 직접 보고 다시 켠다. App Store 자동 업데이트도 끈다.
- **방화벽**: 들어오는 연결을 모두 막는다. cloudflared와 tailscaled는 맥북에서 바깥으로 연결을 연다.

  ```bash
  sudo /usr/libexec/ApplicationFirewall/socketfilterfw --setglobalstate on
  sudo /usr/libexec/ApplicationFirewall/socketfilterfw --setblockall on
  sudo /usr/libexec/ApplicationFirewall/socketfilterfw --setstealthmode on
  ```

- **공유 끔**: 시스템 설정 → 일반 → 공유에서 화면 공유, 파일 공유, 원격 로그인, AirPlay 수신 모두 끈다. AirDrop은 "끔". 원격 접속은 아래 "원격 접속"의 Tailscale SSH로 하고, 원격 로그인(sshd)은 켜지 않는다.
- **배터리**: 충전 상한 도구(예: AlDente)로 80% 안팎에 묶는다. 통풍되는 곳에 둔다.
- **확인**: 같은 와이파이의 다른 기기에서 `nmap -Pn <맥북 IP>`를 돌려 열린 포트가 없는지 본다. 아래 "원격 접속"을 마친 뒤에도 다시 본다.

## 원격 접속 (사람이 한다)

개발 Mac에서 운영 맥북에 SSH로 들어간다. 맥북에는 오픈소스 `tailscaled`를 시스템 데몬으로 띄워 로그인 전에도 붙는다. 왜 이 방식인지는 [ADR 0035](../docs/decisions/0035-ops-remote-access-tailscale.md).

```
개발 Mac(Tailscale 앱) ──WireGuard──▶ 맥북 tailscaled(Tailscale SSH) ──▶ 운영 계정 셸
                       (공개 주소 없음. 직접 못 붙으면 Tailscale 중계를 지난다)
```

1. Tailscale 계정을 만든다(개인 무료). 로그인에 쓰는 계정(Google, GitHub, Apple)에 2단계 인증을 켠다.
2. 맥북 운영 계정에서 오픈소스 데몬을 띄운다. App Store·standalone 앱은 로그인해야 뜨고 SSH 서버가 될 수 없어 쓰지 않는다.

   ```bash
   brew install tailscale
   sudo brew services start tailscale                   # LaunchDaemon. 로그인 전에 뜬다
   sudo tailscale up --ssh --hostname chaekmeokja-ops   # 나온 주소를 다른 기기 브라우저로 열어 로그인
   tailscale status
   ```

3. 관리 콘솔(login.tailscale.com) → Machines → `chaekmeokja-ops` → Disable key expiry. 끄지 않으면 키가 만료되어 붙지 않는다.
4. Access controls의 기본 SSH 규칙(`check`, 내 기기끼리, `autogroup:nonroot`와 `root`)을 그대로 둔다. `check`는 정해진 시간마다 브라우저로 다시 확인한다. 기본 규칙은 root 접속도 허용한다. 뺄지는 SEO-106에서 다시 본다.
5. 개발 Mac에 Tailscale 앱을 깔고 같은 계정으로 로그인한다.
6. 개발 Mac에서 들어간다. 처음과 `check` 시간이 지난 뒤에는 브라우저 확인 주소가 뜬다.

   ```bash
   ssh 운영계정이름@chaekmeokja-ops
   ```

7. 확인:
   - 방화벽 "들어오는 연결 모두 차단"이 켜진 채로 6이 되는지 본다. 막히면 ADR 0035 재검토 조건을 따른다.
   - 같은 와이파이의 다른 기기에서 `nmap -Pn <맥북 IP>`가 여전히 열린 포트를 보이지 않는지 본다.
   - 맥북을 `sudo shutdown -r now`로 다시 켠 뒤, 로그인하지 않고 6이 되는지 본다.

- FileVault를 꺼 두므로(위 "맥북 설정") 예기치 않은 재부팅 뒤에도 tailscaled가 사람 없이 뜬다.
- 화면은 기본으로 보지 않는다. 운영은 셸로 한다(`docker compose`, `colima`, `pmset`). 화면이 꼭 필요하면 맥북 앞에서 화면 공유를 켜고, 방화벽이 바깥을 막은 채로 SSH 터널로만 본다. 끝나면 끈다. Tailscale SSH는 `-L` 포트 포워딩을 받는다(2026-11-18 확인).

  ```bash
  ssh -N -L 5901:localhost:5900 운영계정이름@chaekmeokja-ops   # 다른 창에서
  open vnc://localhost:5901
  ```

## DB 조회

개발 Mac의 DataGrip 같은 도구로 운영 DB를 읽는다. 인터넷에는 열지 않고 위 "원격 접속"의 Tailscale SSH 터널로만 닿는다. 왜 이 방식인지는 [ADR 0036](../docs/decisions/0036-ops-db-access-loopback-tunnel.md).

```
DataGrip ─▶ 개발 Mac localhost:15432 ──ssh -L (Tailscale SSH)──▶ 맥북 127.0.0.1:5432 ─▶ postgres 컨테이너
```

준비(한 번):

1. 사람이 `ops/.env`에 `POSTGRES_READONLY_PASSWORD`를 넣는다(`openssl rand -base64 24`). 비어 있으면 역할을 만들지 않는다.
2. `./deploy.sh`로 postgres에 루프백 포트를 붙인다. postgres가 한 번 다시 떠 API가 잠깐 멈춘다.
3. 이미 있는 볼륨이면 역할 스크립트를 한 번 돌린다.

   ```bash
   docker compose exec postgres sh /docker-entrypoint-initdb.d/20-readonly.sh
   ```

쓸 때:

1. 개발 Mac에서 터널을 연다. 다른 창에서 띄워 두고, 다 보면 Ctrl-C로 닫는다.

   ```bash
   ssh -N -L 15432:localhost:5432 운영계정이름@chaekmeokja-ops
   ```

2. DataGrip: PostgreSQL, Host `localhost`, Port `15432`, Database `POSTGRES_DB` 값, User `chaekmeokja_readonly`, Password는 `POSTGRES_READONLY_PASSWORD`. DataGrip의 SSH 설정은 쓰지 않는다. 연결 옵션의 Read-only도 켠다.

- 이 역할은 모든 표를 읽기만 한다(`pg_read_all_data`). 쓰기는 권한이 없어 실패한다.
- 앱 계정(`POSTGRES_USER`)으로 붙지 않는다. 데이터를 고칠 일은 마이그레이션이나 셸의 `psql`로, 무엇을 왜 고치는지 남기고 한다.
- 결과에는 사용자 문장이 있다. 내보내거나 공유하지 않는다.
- 내 tailnet 기기면 어디서나 같은 방법으로 닿는다. Tailscale이 없는 기기와 같은 와이파이의 다른 기기에서는 닿지 않는다.

### 단계별 이탈 보기

사용자가 시작부터 다시 오기까지 어느 단계에서 멈췄는지 사람 수로 본다. 조회문은 [`queries/funnel.sql`](queries/funnel.sql)이고, 단계의 뜻과 읽을 때 주의할 점은 파일 맨 위에 있다. 결과는 사람 수뿐이라 문장·이메일·ID가 나오지 않는다.

1. 위 "쓸 때"대로 DataGrip을 붙인다.
2. `ops/queries/funnel.sql`을 열어 통째로 돌린다.
3. 기간이나 뺄 계정(본인, 시험 계정)을 바꾸려면 맨 위 `params`의 `since`, `excluded`만 고친다. 고친 값은 커밋하지 않는다.

## 네임서버를 Cloudflare로 (사람이 한다)

`jeongseonghun.com`은 지금 가비아 네임서버다. 등록 업체는 가비아로 두고 네임서버만 바꾼다.

1. 바꾸기 전 지금 레코드를 적어 둔다: `dig +noall +answer jeongseonghun.com A`, `dig +noall +answer www.jeongseonghun.com CNAME`, `dig +noall +answer jeongseonghun.com MX TXT`.
2. Cloudflare 계정을 만들고(Free 플랜) "Add a domain"으로 `jeongseonghun.com`을 넣는다. 가져온 레코드가 1의 목록과 같은지 본다.
3. Vercel 레코드(루트 A, `www` CNAME)는 프록시를 끈다(회색 구름, DNS only). Vercel이 TLS를 직접 발급하기 때문이다.
4. 가비아 → My가비아 → 도메인 관리 → 네임서버 설정에서 Cloudflare가 준 두 이름으로 바꾼다.
5. `dig NS jeongseonghun.com +short`가 Cloudflare 이름을 보일 때까지 기다린다(보통 몇 시간, 길면 하루). Cloudflare 화면이 Active가 된다.
6. `https://jeongseonghun.com/chaekmeokja`(정책 페이지)가 그대로 열리는지 본다.

## R2 버킷 (사람이 한다)

1. Cloudflare 대시보드 → R2 → 결제 수단 등록(무료 한도 안이어도 필요하다).
2. Create bucket: 이름 `chaekmeokja-photos`, Location → "Provide a location hint" → Asia-Pacific(`apac`). 위치 힌트는 처음 만들 때만 정한다.
3. 공개 접근(r2.dev, 커스텀 도메인)은 켜지 않는다. 앱은 presigned URL로만 올리고 본다.
4. R2 → Manage API tokens → Create: 권한 Object Read & Write, 이 버킷만. Access Key ID와 Secret Access Key를 `ops/.env`의 `S3_ACCESS_KEY`, `S3_SECRET_KEY`에, 계정 ID로 `S3_ENDPOINT=https://<계정ID>.r2.cloudflarestorage.com`을 넣는다. `S3_REGION=auto`.
5. CORS는 두지 않는다. 앱이 브라우저가 아니라 필요 없다.

## Tunnel (사람이 한다)

1. 네임서버가 Active가 된 뒤, Zero Trust → Networks → Tunnels → Create a tunnel → Cloudflared. 이름 `chaekmeokja`.
2. Install connector 화면의 토큰(`eyJ…`)만 `ops/.env`의 `TUNNEL_TOKEN`에 넣는다. 안내의 `brew install cloudflared`는 하지 않는다(compose가 띄운다).
3. Public hostname: `chaekmeokja-api` . `jeongseonghun.com`, Service `HTTP`, URL `api:8080`. `api`는 compose의 서버 별칭이다. 나중에 앞에 프록시를 끼우면 별칭만 옮긴다(SEO-68).
4. `docker compose up -d` 뒤 대시보드에서 Tunnel이 HEALTHY인지, 바깥에서 `curl https://chaekmeokja-api.jeongseonghun.com/healthz`가 `UP`인지 본다. `/actuator/prometheus`는 404여야 한다(지표는 8081에만 있다).

## 지표와 알림

SRE 골든 시그널(지연, 트래픽, 오류, 포화)에 작업 큐를 더해 본다(SEO-95). 모두 맥북 안에 있고 외부 업체를 쓰지 않는다. 파일은 [`ops/monitoring/`](monitoring/)와 [`ops/postgres/initdb/`](postgres/initdb/).

```
server:8081/actuator/prometheus ─┐
postgres-exporter:9187 ──────────┼─▶ prometheus(30초, 15일·2GB) ─▶ grafana:3000 ─▶ 메일·슬랙
node-exporter:9100 ──────────────┘                                   ▲
                                         Tunnel 이름 + Cloudflare Access(사람)
```

| 서비스 | `mem_limit` | 하는 일 |
| --- | --- | --- |
| `prometheus` | 256m | 긁고 보관한다. 볼륨 `prometheus-data` |
| `grafana` | 512m | 대시보드·알림. 데이터 소스, 대시보드, 알림 규칙은 파일로 올린다(화면에서 고쳐도 남지 않는다). 볼륨 `grafana-data` |
| `postgres-exporter` | 64m | DB 지표, `pg_stat_statements`, 작업 큐(`queries.yaml`). 읽기 역할 `chaekmeokja_monitor`로 붙는다 |
| `node-exporter` | 64m | VM(2단계는 인스턴스)의 CPU·메모리·디스크. 맥북 본체 디스크·배터리는 보지 않는다 |

- 어느 것도 `ports:`가 없다. 서버 지표는 관리 포트 8081에만 있고 Tunnel은 8080만 가리킨다(`server/src/main/resources/application-ops.yml`).
- VM 메모리 5GB 중 서버·워커·DB 3GB, cloudflared 256MB, 지표 넷 약 900MB.

### 무엇을 보나

대시보드 "책먹자" 폴더의 "책먹자 운영" 하나다.

| 줄 | 패널 | 지표 |
| --- | --- | --- |
| API | 요청 수, p95, 5xx 비율(엔드포인트별) | `http_server_requests_seconds_*`. `uri`는 경로 템플릿(`/books/{id}`)이라 실제 ID가 없다 |
| JVM | 힙, GC 시간, 스레드 | `jvm_*` |
| DB 연결(Hikari) | 사용·쉼·대기, 얻는 시간 | `hikaricp_connections_*` |
| DB | 연결 수, 잠금 대기, DB 크기, 캐시 적중률 | `pg_stat_activity_count`, `chaekmeokja_lock_waits_backends`, `pg_database_size_bytes`, `pg_stat_database_blks_*` |
| 느린 쿼리 | 누적·평균 시간 상위 10(1시간) | `pg_stat_statements_*`. 쿼리 글은 `$1` 모양 앞 120자 |
| 작업 큐 | 기다리는 수, 가장 오래 기다린 나이, 실패·처리(1시간) | `chaekmeokja_jobs_*`(워커 코드는 고치지 않고 DB에서 센다) |
| 기계(VM) | CPU, 메모리, 디스크 남은 비율, load | `node_*` |

- "기다림"은 가져갈 수 있는데 아무도 안 가져간 작업이다: `queued`는 `run_after`부터, 임대가 끝난 `processing`(워커가 죽음)은 `locked_until`부터 센다.
- 느린 쿼리 전문: `docker compose exec postgres psql -U "$POSTGRES_USER" -d "$POSTGRES_DB" -c "SELECT query FROM pg_stat_statements WHERE queryid = <queryid>"`.
- 500ms 넘는 쿼리는 postgres 로그에도 남는다: `docker compose logs postgres | grep duration`. 바인드 값은 남지 않는다(`log_parameter_max_length=0`).
- 서버 로그 한 줄마다 `[<requestId>]`가 있다. 앱이 받은 `X-Request-Id`로 찾는다: `docker compose logs server | grep <requestId>`.

### 띄우기

1. `ops/.env`에 `POSTGRES_MONITOR_PASSWORD`, `GRAFANA_ADMIN_PASSWORD`, `GRAFANA_ALERT_EMAIL`, `GRAFANA_SLACK_WEBHOOK_PAGE`, `GRAFANA_SLACK_WEBHOOK_NEWS`를 채운다(`ops/.env.example`, 웹훅은 아래 "알림"). 하나라도 비면 compose가 시작하지 않는다.
2. `./deploy.sh`. 처음 만드는 DB 볼륨이면 `ops/postgres/initdb/10-monitoring.sh`가 확장·역할·함수를 만든다.
3. **이미 있는 DB 볼륨**이면 한 번 돌린다. 여러 번 돌려도 같다. 비밀번호를 바꿨을 때도 다시 돌린다.

   ```bash
   docker compose exec postgres /docker-entrypoint-initdb.d/10-monitoring.sh
   docker compose restart postgres-exporter
   ```

4. postgres의 `command:`(`shared_preload_libraries` 등)를 처음 켜면 postgres가 한 번 다시 뜬다. 그동안 API가 잠깐 멈춘다.
5. 확인(Grafana를 Tunnel에 붙이기 전에도 된다):

   ```bash
   docker compose ps                     # 넷 다 Up
   docker compose exec prometheus wget -qO- 'http://localhost:9090/api/v1/targets?state=active' | grep -o '"health":"[a-z]*"'   # 넷 다 up
   ```

### Grafana를 Tunnel에 붙이기 (사람이 한다)

1. **Access를 먼저 만든다**(이름을 붙인 순간 열려 있지 않게): Zero Trust → Access → Applications → Add → Self-hosted. 도메인 `chaekmeokja-grafana.jeongseonghun.com`, 정책 Allow, Include → Emails → 내 메일 하나. 로그인 방법은 One-time PIN.
2. Zero Trust → Networks → Tunnels → `chaekmeokja` → Public hostname 추가: `chaekmeokja-grafana` . `jeongseonghun.com`, Service `HTTP`, URL `grafana:3000`. 같은 Tunnel이라 cloudflared를 바꾸지 않는다.
3. 다른 기기에서 열어 Access 화면 → 메일 PIN → Grafana 로그인(`GRAFANA_ADMIN_USER`, `GRAFANA_ADMIN_PASSWORD`) 순서인지 본다. 시크릿 창에서 PIN 없이 Grafana가 보이면 안 된다.
4. `GRAFANA_ROOT_URL`이 이 주소와 같아야 알림 메일의 링크가 맞다.

- Prometheus, exporter, 서버 8081에는 이름을 붙이지 않는다.

### 알림

규칙은 [`ops/monitoring/grafana/provisioning/alerting/rules.yaml`](monitoring/grafana/provisioning/alerting/rules.yaml), 받는 곳은 [`notifications.yaml`](monitoring/grafana/provisioning/alerting/notifications.yaml). 1분마다 본다. 처음 값은 써 보며 조정한다.

```
장애 규칙 ──▶ 운영자 ──▶ 메일 + 슬랙 #인생문장-장애
가입 규칙(channel: news) ──▶ 소식 ──▶ 슬랙 #인생문장-소식
맥북·Tunnel·server 죽음 ──▶ UptimeRobot(바깥) ──▶ 메일 + UptimeRobot 앱 푸시
```

| 규칙 | 조건 | 데이터 없을 때 |
| --- | --- | --- |
| API 5xx 비율 | 5분 5xx 비율 > 5% | 정상(트래픽 없음) |
| API p95 | 10분 p95 > 2초 | 정상 |
| 작업 큐 | 가장 오래 기다린 작업 > 10분 | 알림(큐를 모름) |
| 디스크 | VM 디스크 남은 공간 < 15%가 5분 | 알림 |
| DB 연결 대기 | Hikari 대기 연결 > 0이 5분 | 정상 |
| 지표 수집 끊김 | Prometheus 대상 하나가 `up < 1`이 2분. 대상마다 따로 | 알림(Prometheus를 모름) |
| 새 가입 (`#인생문장-소식`) | 지난 5분 가입 > 0 | 정상 |

- 맥북이 꺼지거나 Tunnel이 끊겨 Grafana도 못 도는 것은 UptimeRobot이 알린다(아래 "바깥 감시").
- **가입 알림**: `monitoring.user_signups()`가 살아 있는 사용자 수, 지난 5분 가입 수, 마지막 가입 시각만 돌려준다(이메일·ID 없음). 마지막 가입 시각을 라벨로 써서 가입마다 새 알림이 된다. 글은 `🎉 새 가입 N명 · 누적 M명`(N은 지난 5분). 탈퇴는 알리지 않는다. 가입 뒤 1~2분에 온다.
- 가입이 하루 수십 명이 되면 `notifications.yaml`의 `소식` 경로 `group_interval`을 `1h`로 늘려 몰아 받는다. 더 늘면 규칙을 끈다.
- 트래픽이 적으면 5xx 한두 개로도 5%를 넘는다. 잦으면 최소 요청 수 조건을 더한다.

**메일 연결 (사람이 한다)**:

1. 보내는 메일 계정을 고른다. 예: Gmail은 2단계 인증 → 앱 비밀번호를 만든다.
2. `ops/.env`: `GF_SMTP_ENABLED=true`, `GF_SMTP_HOST=smtp.gmail.com:587`, `GF_SMTP_USER`, `GF_SMTP_PASSWORD`(앱 비밀번호), `GF_SMTP_FROM_ADDRESS`, 받을 `GRAFANA_ALERT_EMAIL`.
3. `docker compose up -d grafana`.
4. Grafana → Alerting → Contact points → `운영자` → Test. 메일이 오는지 본다.

**슬랙 연결 (사람이 한다)**: 워크스페이스 Jeong Studio의 `#인생문장-장애`(휴대폰 알림 켬), `#인생문장-소식`.

1. https://api.slack.com/apps → Create New App → From scratch. 이름 `인생문장 알림`, 워크스페이스 Jeong Studio.
2. Incoming Webhooks → 켬 → Add New Webhook → `#인생문장-장애`. 한 번 더 → `#인생문장-소식`.
3. `ops/.env`: 장애 채널 주소를 `GRAFANA_SLACK_WEBHOOK_PAGE`, 소식 채널 주소를 `GRAFANA_SLACK_WEBHOOK_NEWS`. 주소는 비밀 값이다. 커밋하거나 채팅에 붙이지 않는다.
4. `./deploy.sh`(grafana 환경 값이 바뀌어 grafana만 다시 뜬다).
5. Grafana → Contact points → `운영자` → Test: 메일과 `#인생문장-장애`에 온다. `소식` → Test: `#인생문장-소식`에만 온다.
6. 주소가 새면 앱 화면에서 그 웹훅을 지우고(Revoke) 새로 만든다.

**처음 한 번 (이미 있는 DB)**: 가입 지표 함수는 initdb 스크립트에 있다. 운영 DB는 이미 있어 저절로 돌지 않으니 위 "띄우기" 3의 명령을 한 번 돌린다. 확인: `docker compose exec prometheus wget -qO- 'http://localhost:9090/api/v1/query?query=chaekmeokja_users_total'`에 값이 있다.

**바깥 감시 (사람이 한다)**: [UptimeRobot](https://uptimerobot.com) 무료, 5분 주기. 무료 요금제는 Slack 연동이 잠겨 있어(2026-12 확인) 메일과 UptimeRobot 앱 푸시로 받는다. 슬랙으로 받으려면 유료 요금제의 Slack 연동을 `#인생문장-장애`에 붙인다.

1. 휴대폰에 UptimeRobot 앱(iOS)을 깔고 같은 계정으로 로그인한다. 알림을 허용한다.
2. New monitor: HTTP(s), URL `https://chaekmeokja-api.jeongseonghun.com/healthz`, 주기 5분. 알림 받을 곳에 계정 메일과 앱(Push)을 체크한다.
3. 확인: `docker compose stop server` → 5~10분 안에 메일과 푸시로 Down. `docker compose start server` → Up이 온다.
4. 정상인데 Down이 오면 Cloudflare의 봇 차단(Security → Bots)이 UptimeRobot을 막는지 본다.

**일부러 일으켜 보기**: 출시 전에 한 번 한다. 워커를 멈추고 가짜 작업 하나를 넣었다가 지운다.

```bash
docker compose stop worker
docker compose exec -T postgres sh -c 'psql -U "$POSTGRES_USER" -d "$POSTGRES_DB"' <<'SQL'
SET session_replication_role = replica;   -- 외래 키 검사를 꺼서 사진 없이 작업 하나만 넣는다
INSERT INTO processing_jobs (job_type, image_id, status, attempts, run_after, created_at, updated_at)
VALUES ('analyze_photo', -1, 'queued', 0, now() - interval '15 minutes', now(), now());
SQL
```

1. 2분 안에 Alerting → Alert rules에서 "가장 오래 기다린 작업 10분 초과"가 Firing이 되고 메일과 `#인생문장-장애`에 오는지 본다.
2. 지운다: 위와 같은 명령에서 SQL만 `DELETE FROM processing_jobs WHERE image_id = -1;`.
3. `docker compose start worker`. 몇 분 뒤 규칙이 Normal로 돌아오고 해제 메일이 온다.

### 설정 바꾸기

`./deploy.sh`는 이미지나 `compose.yml`이 바뀐 서비스만 다시 만든다. 지표 넷은 이미지 태그가 고정이라 평소 배포로 다시 뜨지 않는다. `ops/monitoring/`의 파일만 고치면 Compose는 바뀐 줄 모르고 옛 설정으로 계속 돈다. 파일 하나를 그대로 붙인 것(`prometheus.yml`, `queries.yaml`)은 `git pull`로 파일이 새로 쓰이면 컨테이너가 옛 내용을 계속 본다. 고친 뒤 `ops/`에서 아래를 돌린다.

| 고친 것 | 반영 |
| --- | --- |
| `monitoring/prometheus/prometheus.yml` | `docker compose restart prometheus` |
| `monitoring/grafana/provisioning/**`(데이터 소스, 알림 규칙, 받을 곳) | `docker compose restart grafana` |
| `monitoring/grafana/dashboards/*.json` | 폴더째 붙여 Grafana가 10초마다 다시 읽는다. 안 바뀌면 `docker compose restart grafana` |
| `monitoring/postgres-exporter/queries.yaml` | `docker compose restart postgres-exporter` |
| `postgres/initdb/10-monitoring.sh` | 위 "띄우기" 3의 명령 |
| `compose.yml`의 지표 서비스, `ops/.env`의 `GF_*`·`GRAFANA_*` | `./deploy.sh`(바뀐 서비스만 다시 만든다) |
| `compose.yml`의 postgres `command:` | `./deploy.sh`. postgres가 다시 떠 API가 잠깐 멈추고 `pg_stat_statements` 누적이 0부터 다시 쌓인다 |

- 반영됐는지: Grafana → Alerting → Alert rules에서 규칙 값, Prometheus 대상은 "띄우기" 5의 명령으로 본다.
- 다시 떠도 지표(`prometheus-data`, 15일)와 Grafana 상태(`grafana-data`)는 볼륨에 남는다. 서버를 새로 배포하면 서버 지표가 긁기 한두 번(30초~1분) 동안 빈다.

## Lightsail로 옮기기

ADR 0033 "2단계" 조건이 되면 한다. 하루 안에 끝내는 것이 목표다. 사진은 R2에 그대로 있어 옮기지 않는다. Tunnel을 그대로 쓰면 DNS를 바꾸지 않는다.

1. **Lightsail 준비(사람)**: 서울(ap-northeast-2), Ubuntu 24.04, 4GB(또는 2GB) 인스턴스. 네트워킹 탭 방화벽은 SSH(22)만 두고 내 IP로 좁힌다. HTTP·HTTPS는 열지 않는다.
2. **Docker 설치**: Docker 공식 apt 저장소로 `docker-ce`, `docker-compose-plugin`을 넣는다. `git clone` 뒤 맥북의 `ops/.env`를 안전하게 옮긴다(SEO-66).
3. **이미지 빌드**: Lightsail에서 `cd ops && ./deploy.sh build`(amd64). 아직 띄우지 않는다.
4. **맥북 멈추기**: 맥북에서 `docker compose stop cloudflared server worker`. DB만 남긴다. 이때부터 서비스가 멈춘다.
5. **덤프**: 맥북에서

   ```bash
   docker compose exec -T postgres sh -c 'pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" -Fc' > chaekmeokja.dump
   ```

   `scp`로 Lightsail에 옮긴다. 옮긴 뒤 맥북의 파일은 지운다.
6. **복원**: Lightsail에서 DB만 띄우고 복원한 뒤 나머지를 띄운다.

   ```bash
   docker compose up -d postgres
   docker compose exec -T postgres sh -c 'pg_restore -U "$POSTGRES_USER" -d "$POSTGRES_DB" --no-owner --exit-on-error' < chaekmeokja.dump
   docker compose up -d
   ```

   서버가 뜰 때 Flyway는 이미 적용된 버전을 건너뛴다.
7. **Tunnel 전환**: 같은 `TUNNEL_TOKEN`이라 Lightsail의 cloudflared가 같은 Tunnel에 붙는다. 대시보드 Connectors에 Lightsail만 보이는지 본다. 맥북 cloudflared를 다시 켜지 않는다(둘이 붙으면 요청이 나뉜다). 새 Tunnel을 만들었다면 Public hostname을 새 Tunnel로 옮긴다.
8. **확인**: 바깥에서 `/healthz`가 `UP`, 앱에서 로그인·서재·사진 한 장 분석. 맥북은 일주일 그대로 두었다가 볼륨을 지운다.
9. **기록**: 처리방침의 위탁에 AWS(서울 리전)를 더한다(ADR 0033 "법", SEO-92).

연습: 출시 전에 한 번, 빈 Lightsail 인스턴스로 4~8을 해 보고 걸린 시간을 이 절에 적는다(사람).

## CI 러너

- `server-ci.yml`의 러너는 저장소 변수 `RUNNER_LABELS`(JSON)로 고른다. 없으면 GitHub 서버(`ubuntu-latest`).
- 개발 Mac을 셀프 호스티드 러너로 쓴다(`["self-hosted","macOS"]`). 러너는 `~/actions-runner`, launchd 서비스로 뜬다(`./svc.sh status`).
- Mac이 꺼지거나 잠들면 CI가 대기열에서 기다린다. Docker(colima)가 떠 있어야 Testcontainers가 돈다. Docker 설정은 `~/actions-runner/.env`.
- GitHub 서버로 되돌리려면 변수를 지운다.
- `worker-ci.yml`은 `server-ci.yml`처럼 `RUNNER_LABELS`를 따른다. Testcontainers라 Docker만 있으면 되고, `uv`는 잡이 설치한다.
- `ios-ci.yml`의 `ios-test`는 변수와 상관없이 늘 이 Mac(`[self-hosted, macOS]`)에서 돈다. Xcode와 시뮬레이터 `iPhone 17`이 있어야 한다. `changes`는 `RUNNER_LABELS`를 따른다.
- 지금 `RUNNER_LABELS`가 `["self-hosted","server"]`라 모든 잡이 이 Mac의 러너 셋(`chaekmeokja-mac`, `-2`, `-3`)에서 돈다. 변수를 지우면 GitHub 서버 분(무료 플랜 월 2,000분)을 쓴다. 2026-11 초에 다 썼다.
- 모든 실행이 잡 0개, 워크플로 이름 `BuildFailed`, `startup_failure`로 끝나면 워크플로가 아니라 계정을 본다. `github.com/settings/billing`의 결제 실패 알림과 Budgets(Actions가 `Usage blocked`인지)다. 2026-11-09에는 결제 실패였고 결제 수단을 고치자 풀렸다. 시작하지 못한 실행은 다시 돌릴 수 없으니, PR 본문을 다시 저장해(`edited`) 새로 띄운다.
