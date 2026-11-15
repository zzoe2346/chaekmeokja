# 운영 절차

[ADR 0033](decisions/0033-hosting-macbook-then-lightsail.md)의 1단계(집 MacBook Air M1)와 2단계(Lightsail 서울)를 띄우고 옮기는 절차다. 파일은 [`ops/compose.yml`](../../ops/compose.yml)과 [`ops/.env.example`](../../ops/.env.example).

- 이 문서의 계정 만들기, 결제, DNS 바꾸기, 시스템 설정 바꾸기는 사람이 한다. 에이전트는 하지 않는다.
- 비밀 값 보관·옮기기는 SEO-66, 배포·Flyway 순서는 SEO-68, 로그·백업·바깥 감시는 SEO-69에서 이어 쓴다.

## 구성

```
iOS 앱 ──HTTPS──▶ Cloudflare(chaekmeokja-api.jeongseonghun.com)
                       │ Tunnel(맥북에서 바깥으로 연 연결. 들어오는 포트 없음)
                       ▼
   ┌───────────── ops/compose.yml (ports: 없음) ─────────────┐
   │ cloudflared ──▶ api(server):8080 ──▶ postgres:5432 ◀── worker │
   └──────────────────────────────────────────────────────────┘
iOS 앱 ──presigned URL──▶ Cloudflare R2 ◀── server·worker
```

| 서비스 | 이미지 | 메모 |
| --- | --- | --- |
| `postgres` | `pgvector/pgvector:pg16` | 볼륨 `postgres-data`. 밖에 열지 않는다 |
| `server` | `server/Dockerfile` | 별칭 `api`. 뜰 때 Flyway가 스키마를 맞춘다. `AUTH_DEV_LOGIN=false`를 compose가 박는다 |
| `worker` | `worker/Dockerfile` | 서버가 healthy가 된 뒤 뜬다. `WORKER_VISION_FALLBACK=false`를 compose가 박는다(ADR 0032) |
| `cloudflared` | `cloudflare/cloudflared` | `TUNNEL_TOKEN`으로 붙는다. 공개 이름은 대시보드에서 정한다 |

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
- 서버 health는 컨테이너 안에서만 본다: `docker compose exec server bash -c 'exec 3<>/dev/tcp/127.0.0.1/8080; printf "GET /actuator/health HTTP/1.0\r\n\r\n" >&3; cat <&3'`.
- 멈추기: `docker compose stop`(볼륨은 남는다). `docker compose down -v`는 DB를 지운다. 쓰지 않는다.

## macOS Docker 런타임

| 후보 | 로그인 없이 뜨나 | 비용 | 판단 |
| --- | --- | --- | --- |
| **colima** (고름) | launchd LaunchDaemon으로 뜬다 | 무료(MIT) | 개발 Mac CI에서 이미 쓴다(`dev/git.md` "CI 러너"). CLI라 설정을 글로 남기기 쉽다 |
| Docker Desktop | GUI 로그인이 필요하다 | 개인 무료 | 로그인 없이 다시 뜨지 않는다 |
| OrbStack | GUI 로그인이 필요하다 | 상용은 유료 | 같은 이유로 뺀다 |

1. 운영 계정으로 `brew install colima docker docker-compose`.
2. 처음 한 번 VM을 만든다: `colima start --vm-type vz --cpu 4 --memory 5 --disk 40`. 메모리 8GB 중 5GB를 VM에 준다(서버·워커 1GB씩, DB 1GB, 나머지 여유).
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
5. 컨테이너는 `restart: always`라 VM 안 dockerd가 뜨면 따라 뜬다. 확인: 재부팅 뒤 로그인하지 않고 몇 분 기다린 다음 다른 기기에서 `https://chaekmeokja-api.jeongseonghun.com/actuator/health`.

## 맥북 설정 (사람이 한다)

- **운영 전용 계정**: 개인 Apple ID·iCloud를 붙이지 않은 계정을 따로 만든다. 서비스는 이 계정으로만 돌린다. 다른 계정은 로그아웃한다.
- **FileVault**: 켠다. 예기치 않은 재부팅 뒤에는 사람이 잠금을 풀어야 한다(ADR 0033). 계획한 재시작은 `sudo fdesetup authrestart`.
- **잠자기 끔**:

  ```bash
  sudo pmset -a sleep 0 disksleep 0 displaysleep 5 powernap 0 standby 0 womp 0
  sudo pmset -a disablesleep 1   # 뚜껑을 닫아도 깨어 있게. 닫아 둘 때 열이 빠지는 곳에 둔다
  pmset -g                       # 확인
  ```

- **자동 업데이트 끔**: 시스템 설정 → 일반 → 소프트웨어 업데이트 → 자동 업데이트(ⓘ)에서 모두 끈다. 보안 패치는 한 달에 한 번 직접 보고 `fdesetup authrestart`로 다시 켠다. App Store 자동 업데이트도 끈다.
- **방화벽**: 들어오는 연결을 모두 막는다. cloudflared는 나가는 연결만 쓴다.

  ```bash
  sudo /usr/libexec/ApplicationFirewall/socketfilterfw --setglobalstate on
  sudo /usr/libexec/ApplicationFirewall/socketfilterfw --setblockall on
  sudo /usr/libexec/ApplicationFirewall/socketfilterfw --setstealthmode on
  ```

- **공유 끔**: 시스템 설정 → 일반 → 공유에서 화면 공유, 파일 공유, 원격 로그인, AirPlay 수신 모두 끈다. AirDrop은 "끔".
- **배터리**: 충전 상한 도구(예: AlDente)로 80% 안팎에 묶는다. 통풍되는 곳에 둔다.
- **확인**: 같은 와이파이의 다른 기기에서 `nmap -Pn <맥북 IP>`를 돌려 열린 포트가 없는지 본다.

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
4. `docker compose up -d` 뒤 대시보드에서 Tunnel이 HEALTHY인지, 바깥에서 `curl https://chaekmeokja-api.jeongseonghun.com/actuator/health`가 `UP`인지 본다.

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
8. **확인**: 바깥에서 `/actuator/health`가 `UP`, 앱에서 로그인·서재·사진 한 장 분석. 맥북은 일주일 그대로 두었다가 볼륨을 지운다.
9. **기록**: 처리방침의 위탁에 AWS(서울 리전)를 더한다(ADR 0033 "법", SEO-92).

연습: 출시 전에 한 번, 빈 Lightsail 인스턴스로 4~8을 해 보고 걸린 시간을 이 절에 적는다(사람).
