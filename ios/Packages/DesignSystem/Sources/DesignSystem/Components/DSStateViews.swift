import SwiftUI

// 화면 전체의 빈 화면·에러·로딩 상태(SEO-171). 문구는 쓰는 앱이 넘긴다. 패키지는 카탈로그를 모른다.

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
public struct DSLoadingState: View {
    public init() {}

    public var body: some View {
        ProgressView()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
