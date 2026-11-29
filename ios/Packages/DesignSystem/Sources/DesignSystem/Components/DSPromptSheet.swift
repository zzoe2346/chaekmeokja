import SwiftUI

/// 흐름 중간에 무언가를 묻는 시트의 틀. 위에 닫기(왼쪽)와 단계 점(가운데), 가운데 스크롤 본문, 아래 `DSBottomBar`.
/// 알림 묻기, 해보기 제안처럼 답하거나 건너뛰는 시트가 같이 쓴다.
///
/// 시트 높이(`presentationDetents`)는 쓰는 화면이 정한다. 한 번에 시트는 하나만 띄운다.
public struct DSPromptSheet<Content: View, Bar: View>: View {
    /// 위 줄의 닫기 버튼.
    public struct Close {
        public let label: String
        public let action: @MainActor () -> Void

        public init(label: String, action: @escaping @MainActor () -> Void) {
            self.label = label
            self.action = action
        }
    }

    /// 단계 점. `current`는 0부터.
    public struct Step: Equatable, Sendable {
        public let current: Int
        public let total: Int

        public init(current: Int, total: Int) {
            self.current = current
            self.total = total
        }
    }

    let close: Close?
    let step: Step?
    let content: Content
    let bar: Bar

    public init(
        close: Close? = nil, step: Step? = nil, @ViewBuilder content: () -> Content, @ViewBuilder bar: () -> Bar
    ) {
        self.close = close
        self.step = step
        self.content = content()
        self.bar = bar()
    }

    /// 위 줄을 그리는지. 닫기도 단계도 없으면 그리지 않는다.
    public var showsTopBar: Bool { close != nil || (step.map { $0.total > 1 } ?? false) }

    public var body: some View {
        ScrollView {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, DSSpacing.s5)
                .padding(.top, showsTopBar ? DSSpacing.s2 : DSSpacing.s6)
                .padding(.bottom, DSSpacing.s4)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaBar(edge: .top) {
            if showsTopBar { topBar }
        }
        .dsBottomBar { bar }
    }

    private var topBar: some View {
        ZStack {
            if let step, step.total > 1 {
                DSStepIndicator(current: step.current, total: step.total)
            }
            HStack {
                if let close {
                    Button(close.label, systemImage: "xmark", action: close.action)
                        .labelStyle(.iconOnly)
                        .dsTextStyle(.itemTitle)
                        .frame(minWidth: DSSpacing.tapMin, minHeight: DSSpacing.tapMin)
                        .dsGlass()
                        .buttonBorderShape(.circle)
                }
                Spacer()
            }
        }
        .padding(.horizontal, DSSpacing.s4)
        .padding(.top, DSSpacing.s4)
        .padding(.bottom, DSSpacing.s1)
    }
}
