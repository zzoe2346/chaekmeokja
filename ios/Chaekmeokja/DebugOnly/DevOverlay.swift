#if DEBUG
    import DesignSystem
    import SwiftUI
    import UIKit

    /// 개발 앱 전용: 모든 화면(시트, 전체 화면 포함) 위에 떠 있는 렌치 버튼.
    ///
    /// 앱 창 위에 투명한 창을 하나 더 띄우고 버튼과 그 위에 띄운 시트만 터치를 받는다.
    /// 누르면 개발 도구 시트를 연다. 버튼은 끌어서 옮길 수 있고, 놓으면 가까운 옆 가장자리에 붙는다.
    @MainActor
    enum DevOverlay {
        private static var window: UIWindow?

        /// `-screen`(카탈로그 포함)으로 연 가짜 화면과 테스트 실행에서는 띄우지 않는다.
        nonisolated static func shouldInstall(arguments: [String], environment: [String: String]) -> Bool {
            !arguments.contains("-screen") && environment["XCTestConfigurationFilePath"] == nil
        }

        static func install(appModel: AppModel) {
            let process = ProcessInfo.processInfo
            guard window == nil,
                shouldInstall(arguments: process.arguments, environment: process.environment),
                let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
            else { return }
            let overlay = PassthroughWindow(windowScene: scene)
            overlay.windowLevel = .alert + 1
            let controller = DevOverlayController(appModel: appModel)
            overlay.rootViewController = controller
            overlay.isHidden = false
            window = overlay
            // `-devToolsOpen`: 누르기 없이 시트를 연 채로 시작한다(스크린샷용).
            if process.arguments.contains("-devToolsOpen") {
                Task {
                    try? await Task.sleep(for: .seconds(1))
                    controller.openTools(large: true)
                }
            }
        }
    }

    /// 버튼과 그 위에 띄운 화면만 터치를 받고, 나머지는 아래 앱 창으로 넘긴다.
    private final class PassthroughWindow: UIWindow {
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            guard let hit = super.hitTest(point, with: event) else { return nil }
            return hit === rootViewController?.view ? nil : hit
        }
    }

    private final class DevOverlayController: UIViewController {
        private let appModel: AppModel
        private let button = UIButton(type: .system)
        private let returnButton = CatalogReturnButton()
        /// 칙칙함 빼기 시험 단계 버튼. 렌치 위에 붙어 다니고, 누르면 다음 단계로.
        private let stageButton = UIButton(type: .system)
        private static let size: CGFloat = 44
        private static let margin: CGFloat = 12
        private static let positionKey = "devOverlayButtonY"

        init(appModel: AppModel) {
            self.appModel = appModel
            super.init(nibName: nil, bundle: nil)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func viewDidLoad() {
            super.viewDidLoad()
            view.backgroundColor = .clear
            var config = UIButton.Configuration.filled()
            config.image = UIImage(systemName: "wrench.and.screwdriver")
            config.cornerStyle = .capsule
            config.baseBackgroundColor = UIColor.label.withAlphaComponent(0.75)
            config.baseForegroundColor = .systemBackground
            button.configuration = config
            button.accessibilityLabel = "개발 도구"
            button.addTarget(self, action: #selector(buttonTapped), for: .touchUpInside)
            button.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(drag(_:))))
            button.layer.shadowColor = UIColor.black.cgColor
            button.layer.shadowOpacity = 0.2
            button.layer.shadowRadius = 6
            button.layer.shadowOffset = CGSize(width: 0, height: 2)
            view.addSubview(button)
            var stageConfig = UIButton.Configuration.filled()
            stageConfig.cornerStyle = .capsule
            stageConfig.baseBackgroundColor = UIColor.label.withAlphaComponent(0.75)
            stageConfig.baseForegroundColor = .systemBackground
            stageConfig.contentInsets = NSDirectionalEdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8)
            stageButton.configuration = stageConfig
            stageButton.accessibilityLabel = "색 시험 단계"
            stageButton.addTarget(self, action: #selector(stageTapped), for: .touchUpInside)
            updateStageTitle()
            view.addSubview(stageButton)
        }

        @objc private func stageTapped() {
            DevColorStage.shared.advance()
            updateStageTitle()
        }

        private func updateStageTitle() {
            var title = AttributedString("색 " + DSColorStage.current.title)
            title.font = .systemFont(ofSize: 12, weight: .semibold)
            stageButton.configuration?.attributedTitle = title
        }

        /// 단계 버튼을 렌치 버튼 바로 위 가운데에 둔다.
        private func placeStageButton() {
            let width: CGFloat = 76
            let height: CGFloat = 30
            stageButton.frame = CGRect(
                x: min(max(button.center.x - width / 2, 4), view.bounds.width - width - 4),
                y: button.frame.minY - height - 8, width: width, height: height)
        }

        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            defer { placeStageButton() }
            guard button.frame == .zero else { return }
            // 기본 자리: 오른쪽 아래, 탭 바와 아래 버튼 위.
            let savedY = UserDefaults.standard.object(forKey: Self.positionKey) as? CGFloat
            let y = savedY ?? view.bounds.height - view.safeAreaInsets.bottom - 160
            button.frame = CGRect(
                x: view.bounds.width - Self.size - Self.margin, y: y, width: Self.size, height: Self.size)
        }

        @objc private func buttonTapped() {
            openTools(large: false)
        }

        func openTools(large: Bool) {
            guard presentedViewController == nil else { return }
            let model = DevToolsModel(
                appModel: appModel, dataStore: appModel.dataStore, defaults: .standard,
                openCatalog: { [weak self] in self?.openCatalog() },
                openProduction: { [weak self] screen, state in self?.openProduction(screen, state: state) })
            let host = UIHostingController(
                rootView: DevToolsView(model: model) { [weak self] in self?.dismiss(animated: true) })
            if let sheet = host.sheetPresentationController {
                sheet.detents = [.medium(), .large()]
                sheet.prefersGrabberVisible = true
                if large { sheet.selectedDetentIdentifier = .large }
            }
            present(host, animated: true)
        }

        /// 시트를 닫은 뒤 카탈로그를 전체 화면으로 연다. 카탈로그의 "닫기"로 원래 화면에 돌아온다.
        private func openCatalog() {
            let present = { [weak self] in
                guard let self else { return }
                let host = UIHostingController(
                    rootView: ScreenCatalogView { [weak self] in self?.dismiss(animated: true) })
                host.modalPresentationStyle = .fullScreen
                self.present(host, animated: true)
            }
            if presentedViewController != nil {
                dismiss(animated: true, completion: present)
            } else {
                present()
            }
        }

        /// 시트를 닫은 뒤 실제 화면(가짜 데이터)을 전체 화면으로 연다(SEO-285).
        /// 왼쪽 가운데 "개발 도구" 단추로 닫고 개발 도구 시트를 다시 연다.
        private func openProduction(_ screen: Screen, state: ScreenState) {
            let present = { [weak self] in
                guard let self else { return }
                let host = UIHostingController(rootView: ScreenLaunchView(launch: ScreenLaunch(screen, state: state)))
                host.modalPresentationStyle = .fullScreen
                self.present(host, animated: true) {
                    self.returnButton.show(title: "개발 도구", accessibilityLabel: "개발 도구로") { [weak self] in
                        guard let self else { return }
                        self.returnButton.hide()
                        self.dismiss(animated: true) { self.openTools(large: true) }
                    }
                }
            }
            if presentedViewController != nil {
                dismiss(animated: true, completion: present)
            } else {
                present()
            }
        }

        @objc private func drag(_ gesture: UIPanGestureRecognizer) {
            let move = gesture.translation(in: view)
            button.center = CGPoint(x: button.center.x + move.x, y: button.center.y + move.y)
            gesture.setTranslation(.zero, in: view)
            placeStageButton()
            guard gesture.state == .ended || gesture.state == .cancelled else { return }
            let safe = view.safeAreaInsets
            let half = Self.size / 2
            let x =
                button.center.x < view.bounds.midX
                ? half + Self.margin : view.bounds.width - half - Self.margin
            let y = min(max(button.center.y, safe.top + half), view.bounds.height - safe.bottom - half)
            button.center = CGPoint(x: x, y: y)
            placeStageButton()
            UserDefaults.standard.set(y - half, forKey: Self.positionKey)
        }
    }
#endif
