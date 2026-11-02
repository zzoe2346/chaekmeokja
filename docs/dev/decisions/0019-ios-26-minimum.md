# 0019. iOS 앱은 iOS 26 이상만 지원한다

- 상태: 채택
- 날짜: 2026-11-02

## 맥락

iOS 프로젝트를 만들기 전에 최소 지원 버전을 정해야 했다(`open-questions.md` "iOS 프로젝트"). 디자인 시스템(`design/design-system.md` "Liquid Glass")은 iOS 26의 `.glassEffect`, `.buttonStyle(.glassProminent)`, `GlassEffectContainer`를 전제로 그렸다.

## 결정

최소 지원 버전은 iOS 26으로 한다.

## 근거

- 디자인 시스템의 유리 컴포넌트를 분기 없이 그대로 쓸 수 있다. 버전을 낮추면 `if #available(iOS 26, *)` 분기와 대체 모양을 따로 만들고 확인해야 한다.
- 대안 iOS 18은 더 많은 기기를 받지만, 포트폴리오 단계라 사용자 수보다 코드 단순함이 중요하다.

## 대가와 재검토 조건

- iOS 26으로 올리지 않은 기기에서는 설치할 수 없다.
- 출시를 앞두고 지원 기기 범위가 문제 되면 다시 본다.
