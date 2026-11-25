# 0035. 운영 맥북 원격 접속은 Tailscale SSH(오픈소스 tailscaled)로 한다

- 상태: 채택
- 날짜: 2026-11-18

## 맥락

- 운영 맥북(ADR 0033 1단계)은 들어오는 연결을 모두 막고, 원격 로그인과 화면 공유를 꺼 두었다(`ops/README.md` "맥북 설정").
- 배포·로그 보기·복구를 하려면 개발 Mac에서 맥북에 들어가야 한다. 지금은 맥북 앞에 가야 한다.
- 공유기는 운영자가 산 ipTIME이라 포트를 열 수는 있다(ADR 0033). 열면 공인 IP에 입구가 생기고, 바뀌는 공인 IP도 따로 챙겨야 한다.
- 서비스는 로그인 없이 뜬다(colima LaunchDaemon). 원격 접속도 로그인 전에 되어야 한다.

## 결정

- 맥북에 Homebrew의 오픈소스 `tailscaled`를 시스템 데몬으로 띄우고 Tailscale SSH를 켠다(`tailscale up --ssh`).
- macOS 원격 로그인(sshd)과 화면 공유는 끈 채로 둔다. 방화벽 "들어오는 연결 모두 차단"도 그대로 둔다.
- 개발 Mac은 Tailscale 앱으로 같은 tailnet에 붙고, 평범한 `ssh`로 들어간다.
- 화면이 꼭 필요할 때만 화면 공유를 잠깐 켜고 SSH 포트 포워딩으로 본다. 끝나면 끈다.

## 근거

| 후보 | 장점 | 단점 |
| --- | --- | --- |
| **Tailscale SSH, 오픈소스 tailscaled** (고름) | 공개 주소가 없다. 로그인 전에 뜬다. sshd를 켜지 않아 맥북에 열린 포트가 생기지 않는다(확인 단계를 둔다) | 새 외부 서비스. GUI가 없어 CLI로만 관리한다 |
| Tailscale 앱(App Store·standalone) | 설치가 쉽다 | 로그인해야 뜬다. Tailscale SSH 서버가 될 수 없어 sshd와 방화벽을 열어야 한다 |
| Cloudflare Tunnel + Access로 SSH | 이미 쓰는 업체 | 공개 이름이 생긴다. cloudflared가 colima VM 안에 있어 맥 호스트의 22번에 닿게 하려면 sshd를 열어야 한다. 화면 공유는 WARP 사설망이 더 필요하다 |
| 공유기 포트 열기 | 업체 없음 | 공인 IP에 SSH 입구가 생겨 바깥 누구나 두드릴 수 있다. 공인 IP가 바뀌면 DDNS가 필요하다. 맥북의 sshd와 방화벽도 열어야 한다 |

- 법(SEO-92): Tailscale은 접속 경로의 키와 기기 목록만 다룬다. 트래픽은 두 기기 사이 WireGuard로 암호화되고, 중계(DERP)를 지나도 Tailscale은 풀 수 없다. 사용자 데이터를 맡기지 않으므로 처리방침의 위탁에 더하지 않는다.
- 개인 플랜은 무료다(2026-11-18 기준).

출처(2026-11-18 확인):

- [macOS 세 가지 변형](https://tailscale.com/docs/concepts/macos-variants): 오픈소스 tailscaled만 로그인 전에 뜨고 Tailscale SSH 서버가 된다
- [Tailscale SSH](https://tailscale.com/docs/features/tailscale-ssh)

## 대가와 재검토 조건

- FileVault를 끄므로(ADR 0033 "FileVault를 끈 까닭") 예기치 않은 재부팅 뒤에도 tailscaled가 사람 없이 뜬다. FileVault를 다시 켜면 재부팅 뒤 잠금을 풀 때까지 원격 접속도 끊긴다. macOS 26의 잠금 전 SSH 풀기는 sshd를 켜야 하고 Tailscale이 뜨기 전이라 같은 망에서만 닿는다.
- Tailscale 계정이 맥북 접속의 열쇠다. 계정에 2단계 인증을 켠다.
- 오픈소스 tailscaled가 macOS에서 깨지거나 Tailscale SSH가 방화벽에 막히면, Tailscale 앱 + sshd(Tailscale 주소에서만 듣게)로 바꾼다.
- Lightsail로 옮기면(ADR 0033 2단계) 같은 방식을 Linux에서 쓰고, Lightsail 방화벽의 SSH(22)를 닫을지 다시 본다.
