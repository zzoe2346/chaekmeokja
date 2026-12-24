---
paths:
  - "ops/**"
---

# 운영 (ops/)

절차는 `ops/README.md`. 에이전트가 지킬 것만 여기 둔다.

- 계정 만들기, 결제, DNS 바꾸기, 시스템 설정 바꾸기는 사람이 한다. 에이전트는 하지 않는다.
- `ops/`의 md가 아닌 파일을 고치면 `pr-check`가 block한다(dependency).
- `docker compose down -v`는 DB를 지운다. 쓰지 않는다. 멈출 때는 `docker compose stop`.
- 운영 서버 health는 컨테이너 안에서 본다(운영 프로필은 actuator를 8081로 옮겨 8080에 `/actuator/health`가 없다).
- 운영 DB는 읽기 전용 역할(`chaekmeokja_readonly`)로만 읽는다. 앱 계정으로 붙지 않는다. 결과에는 사용자 문장이 있으니 내보내지 않는다.
