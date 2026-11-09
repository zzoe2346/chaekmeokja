import APIClient
import Foundation
import SwiftUI

@main
struct ChaekmeokjaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appModel: AppModel
    private let service: APIService

    init() {
        let tokenStore = KeychainTokenStore(service: "com.chaekmeokja.app.tokens")
        let baseURL = AppLinks.url(forInfoKey: "APIBaseURL") ?? URL(string: "https://api.chaekmeokja.app/v1")!
        let service = APIService.live(baseURL: baseURL, tokenStore: tokenStore)
        self.service = service
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        _appModel = State(
            initialValue: AppModel(
                appVersion: version,
                tokenStore: tokenStore,
                appConfigAPI: service,
                meAPI: service,
                configStore: AppConfigStore(defaults: .standard),
                urlOpener: SystemURLOpener(),
                agreementAPI: service,
                libraryAPI: service,
                booksAPI: service,
                bookAddAPI: service,
                highlightsAPI: service,
                allBooksAPI: service,
                highlightDetailAPI: service,
                highlightEditAPI: service,
                actionsAPI: service,
                bookDetailAPI: service,
                bookEditAPI: service,
                authAPI: service,
                appleSignIn: AppleSignIn(authorizer: SystemAppleAuthorizer()),
                photosAPI: service,
                notificationAuthorizer: SystemNotificationAuthorizer(),
                remoteRegisterer: SystemRemoteNotificationRegisterer(),
                devicesAPI: service,
                deviceIdentity: DeviceIdentity(defaults: .standard),
                sessionStartAPI: service
            )
        )
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appModel)
                .task {
                    appDelegate.appModel = appModel
                    await appModel.start()
                }
                .task {
                    for await event in service.events {
                        appModel.handle(event)
                    }
                }
        }
    }
}
