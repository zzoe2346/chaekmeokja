# 0027. 최소 iOS는 26.0이다

- 상태: 채택
- 날짜: 2026-11-08

## 맥락

- iOS 코드를 시작하려면 최소 지원 버전을 정해야 한다. 디자인 시스템은 Liquid Glass(`.glassEffect`, `.glassProminent`, `GlassEffectContainer`)를 전제로 한다(`docs/design/design-system.md`).
- 아직 사용자가 없다.

## 결정

- 앱 타깃과 로컬 패키지 모두 최소 iOS 26.0(`IPHONEOS_DEPLOYMENT_TARGET = 26.0`, `platforms: [.iOS(.v26)]`).
- Liquid Glass API를 `if #available` 분기 없이 쓴다.

## 근거

| 후보 | 장점 | 단점 |
| --- | --- | --- |
| **iOS 26** (고름) | 분기 없이 새 API를 쓴다. 테스트할 조합이 하나다 | 옛 기기 사용자는 설치할 수 없다 |
| iOS 18 | 설치할 수 있는 기기가 더 많다 | 디자인 시스템의 모든 유리 효과에 대체 화면을 따로 만든다 |

- 사용자가 없는 지금은 코드 단순함이 먼저다. 닫은 초안(#21)의 0019와 같은 결론이다.

## 대가와 재검토 조건

- 출시 전 사용자 조사에서 iOS 26 미만 기기 비율이 크면 다시 본다. 버전을 내리면 유리 효과마다 대체 화면이 필요하다.
