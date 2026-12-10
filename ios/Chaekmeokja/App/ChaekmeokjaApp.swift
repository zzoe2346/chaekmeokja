import APIClient
import DesignSystem
import Foundation
import SwiftUI

@main
struct ChaekmeokjaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appModel: AppModel
    @Environment(\.scenePhase) private var scenePhase
    private let service: APIService
    #if DEBUG
        /// 실행 인자 `-screen <case>`로 연 화면. 있으면 서버 대신 가짜 데이터로 그 화면만 그린다.
        @State private var screenLaunch: ScreenLaunch?
        /// 실행 인자 `-screen catalog`로 연 화면·상태 카탈로그.
        @State private var showsCatalog = false
    #endif

    init() {
        DSFont.register()
        #if DEBUG
            let arguments = ProcessInfo.processInfo.arguments
            DevColorStage.applySaved(arguments: arguments)
            ScreenCatalog.dumpIfRequested(arguments)
            _showsCatalog = State(initialValue: ScreenCatalog.isRequested(arguments))
            _screenLaunch = State(
                initialValue: Screen(arguments: arguments).map {
                    ScreenLaunch($0, state: ScreenState(arguments: arguments))
                })
        #endif
        let tokenStore = KeychainTokenStore(service: "com.chaekmeokja.app.tokens")
        let baseURL =
            AppLinks.url(forInfoKey: "APIBaseURL")
            ?? URL(string: "https://chaekmeokja-api.jeongseonghun.com/v1")!
        let service = APIService.live(baseURL: baseURL, tokenStore: tokenStore)
        self.service = service
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let model = AppModel(
            appVersion: version,
            tokenStore: tokenStore,
            appConfigAPI: service,
            meAPI: service,
            configStore: AppConfigStore(defaults: .standard),
            urlOpener: InAppURLOpener.legalPages(system: SystemURLOpener(), presentInApp: SafariSheet.present),
            agreementAPI: service,
            libraryAPI: service,
            booksAPI: service,
            bookAddAPI: service,
            bookSearchAPI: service,
            highlightsAPI: service,
            allBooksAPI: service,
            highlightDetailAPI: service,
            highlightEditAPI: service,
            highlightFeelingAPI: service,
            bookDetailAPI: service,
            bookEditAPI: service,
            authAPI: service,
            appleSignIn: AppleSignIn(authorizer: SystemAppleAuthorizer()),
            photosAPI: service,
            notificationAuthorizer: SystemNotificationAuthorizer(),
            onboardingAPI: service,
            remoteRegisterer: SystemRemoteNotificationRegisterer(),
            devicesAPI: service,
            deviceIdentity: DeviceIdentity(defaults: .standard),
            sessionStartAPI: service,
            sessionReadingAPI: service,
            sessionCancelAPI: service,
            drawerAPI: service,
            photoUploadAPI: service,
            backgroundUploader: BackgroundURLSessionUploader.shared,
            photoRootDirectory: URL.applicationSupportDirectory,
            reviewAPI: service,
            reviewSentencesAPI: service,
            reviewSaveAPI: service,
            reviewRecommendAPI: service,
            settingsAPI: service,
            deviceUnregisterAPI: service,
            accountDeleteAPI: service,
            sessionSummaryAPI: service,
            statsAPI: service
        )
        _appModel = State(initialValue: model)
        // 화면 없이 백그라운드로 깨어나도 PUT 끝 알림을 받게 앱을 만들 때 넣는다.
        BackgroundURLSessionUploader.shared.setOnFinish { key, succeeded in
            await model.uploadFinished(key: key, succeeded: succeeded)
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                #if DEBUG
                    if showsCatalog {
                        ScreenCatalogView()
                    } else if let screenLaunch {
                        ScreenLaunchView(launch: screenLaunch)
                    } else {
                        liveRoot
                    }
                #else
                    liveRoot
                #endif
            }
            // 가운데 캡슐(`.dsNotice`)을 시트 위에서도 같은 자리에 띄우는 창. 앱에 하나.
            .dsNoticeHost()
        }
    }

    /// 서버에 붙은 앱 루트.
    private var liveRoot: some View {
        RootView()
            #if DEBUG
                .id(DevColorStage.shared.revision)
            #endif
            .environment(appModel)
            .environment(appModel.dataStore)
            .task {
                appDelegate.appModel = appModel
                #if DEBUG
                    DevOverlay.install(appModel: appModel)
                #endif
                await appModel.start()
            }
            .task {
                for await _ in ConnectivityWatcher.restorations() {
                    appModel.triggerUploads()
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { appModel.triggerUploads() }
            }
            .task {
                for await event in service.events {
                    appModel.handle(event)
                }
            }
    }
}
