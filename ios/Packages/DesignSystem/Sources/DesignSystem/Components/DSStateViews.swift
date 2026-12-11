import SwiftUI

// 화면 전체의 빈 화면·에러·로딩 상태. 문구는 쓰는 앱이 넘긴다. 패키지는 카탈로그를 모른다.

/// 보일 것이 없는 화면. 제목과 설명, 다음 할 일 버튼을 둘 수 있다. "다시 해 보기"는 없다.
public struct DSEmptyState<Actions: View>: View {
    public struct Parts {
        public let systemImage: String
        public let title: String
        public let detail: String?
    }

    let title: String
    let detail: String?
    let systemImage: String
    let actions: Actions

    public init(title: String, detail: String? = nil, systemImage: String, @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.detail = detail
        self.systemImage = systemImage
        self.actions = actions()
    }

    public var parts: Parts {
        Parts(systemImage: systemImage, title: title, detail: detail)
    }

    public var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: systemImage)
        } description: {
            if let detail { Text(detail) }
        } actions: {
            actions
        }
    }
}

extension DSEmptyState where Actions == EmptyView {
    /// 버튼 없는 빈 화면.
    public init(title: String, detail: String? = nil, systemImage: String) {
        self.init(title: title, detail: detail, systemImage: systemImage) { EmptyView() }
    }
}

/// 불러오지 못한 화면. 제목, 본문, 주요 버튼 "다시 해 보기", 보조 버튼 하나(닫기 등)를 둔다.
public struct DSErrorState: View {
    public struct Parts {
        public let systemImage: String
        public let title: String
        public let message: String
        public let retry: DSPartAction
        public let secondary: DSPartAction?
    }

    let title: String
    let message: String
    let retryTitle: String
    let systemImage: String
    let secondary: DSPartAction?
    let onRetry: @MainActor () -> Void

    public init(
        title: String,
        message: String,
        retryTitle: String,
        systemImage: String = "exclamationmark.triangle",
        secondary: DSPartAction? = nil,
        onRetry: @escaping @MainActor () -> Void
    ) {
        self.title = title
        self.message = message
        self.retryTitle = retryTitle
        self.systemImage = systemImage
        self.secondary = secondary
        self.onRetry = onRetry
    }

    public var parts: Parts {
        Parts(
            systemImage: systemImage, title: title, message: message,
            retry: DSPartAction(title: retryTitle, perform: onRetry), secondary: secondary)
    }

    public var body: some View {
        let parts = parts
        ContentUnavailableView {
            Label(parts.title, systemImage: parts.systemImage)
        } description: {
            Text(parts.message)
        } actions: {
            Button(parts.retry.title, action: parts.retry.perform)
                .dsPrimary()
            if let secondary = parts.secondary {
                Button(secondary.title, action: secondary.perform)
                    .dsText()
                    .disabled(!secondary.isEnabled)
            }
        }
    }
}

/// 화면 전체를 불러오는 동안. 가운데 돌림표 하나.
/// 응답이 빠르면 번쩍이지 않게 `dsLoadingIndicatorDelay`(앱 설정 값) 동안은 빈 화면이고, 그 뒤에도 안 오면 돌림표가 흐려지며 나타난다.
/// 값이 없으면(설정을 받기 전, 칸이 없는 서버) 곧바로 보인다. 내용으로 바뀌는 것은 화면의 `.dsPhaseTransition`이 맡는다.
public struct DSLoadingState: View {
    @Environment(\.dsLoadingIndicatorDelay) private var delay
    @State private var isShown = false

    public init() {}

    public var body: some View {
        let isVisible = delay == nil || isShown
        ProgressView()
            .opacity(isVisible ? 1 : 0)
            // 숨긴 동안에는 VoiceOver도 "진행 중"을 읽지 않는다.
            .accessibilityHidden(!isVisible)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .task(id: delay) {
                guard delay != nil, !isShown else { return }
                guard await DSLoadingDelay.waitToShow(after: delay, clock: ContinuousClock()) else { return }
                DSMotion.perform(DSMotion.fade) { isShown = true }
            }
    }
}

/// 목록 끝에서 다음 쪽을 받는 동안 끝 줄 자리의 작은 돌림표. 실패 줄("더 불러오지 못했어요")과 같은 자리.
public struct DSLoadingMoreRow: View {
    public init() {}

    public var body: some View {
        ProgressView()
            .controlSize(.small)
            .frame(maxWidth: .infinity, minHeight: DSSpacing.tapMin)
    }
}

/// 카드 안에서 무언가를 기다리는 한 줄. 작은 돌림표와 흐린 글자("문장을 찾고 있어요").
/// 다 받으면 화면이 이 줄 자리에 내용을 그린다.
public struct DSLoadingRow: View {
    let text: String

    public init(_ text: String) {
        self.text = text
    }

    public var body: some View {
        HStack(spacing: DSSpacing.s2) {
            ProgressView().controlSize(.small)
            Text(text).dsTextStyle(.body).foregroundStyle(DSColor.inkSecondary)
        }
        .padding(.vertical, DSSpacing.s2)
        .accessibilityElement(children: .combine)
    }
}

/// 돌림표를 늦춰 보이는 기다림. `DSLoadingState`가 쓰고, 테스트가 시계를 넣어 본다.
public enum DSLoadingDelay {
    /// `delay`만큼 기다린 뒤 돌림표를 보일지. nil이면 기다리지 않고 true. 그 전에 취소되면(내용이 와서 사라짐) false.
    public static func waitToShow(after delay: Duration?, clock: any Clock<Duration>) async -> Bool {
        guard let delay else { return true }
        do {
            try await clock.sleep(for: delay)
        } catch {
            return false
        }
        return !Task.isCancelled
    }
}

extension EnvironmentValues {
    /// 돌림표를 보이기 전 기다림. 앱 루트가 `GET /app-config`의 값을 넣는다. nil이면 곧바로 보인다.
    @Entry public var dsLoadingIndicatorDelay: Duration?
}
