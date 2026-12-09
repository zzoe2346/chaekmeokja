#if DEBUG
    import DesignSystem
    import Foundation
    import Observation

    /// 칙칙함 빼기 시험 단계(`DSColorStage`)를 고르고 기억한다. 개발 도구 단계 버튼이 바꾼다.
    @MainActor @Observable
    final class DevColorStage {
        static let shared = DevColorStage()
        /// 바뀔 때마다 오르는 값. 앱 루트가 `.id`로 받아 화면을 새로 그린다.
        private(set) var revision = 0

        nonisolated private static let suite = "com.chaekmeokja.dev.palette"
        nonisolated private static let key = "colorStage"

        /// 실행 인자 `-colorStage <0~3>`이 먼저고, 없으면 저장한 단계. 테스트에서는 늘 지금 값이다.
        nonisolated static func applySaved(
            arguments: [String], environment: [String: String] = ProcessInfo.processInfo.environment
        ) {
            guard environment["XCTestConfigurationFilePath"] == nil else {
                DSColorStage.current = .now
                return
            }
            if let flag = arguments.firstIndex(of: "-colorStage"), flag + 1 < arguments.count,
                let raw = Int(arguments[flag + 1]), let stage = DSColorStage(rawValue: raw)
            {
                DSColorStage.current = stage
                return
            }
            let raw = UserDefaults(suiteName: suite)?.integer(forKey: key) ?? 0
            DSColorStage.current = DSColorStage(rawValue: raw) ?? .now
        }

        /// 다음 단계로. 마지막 다음은 지금 값.
        func advance() {
            let next = DSColorStage(rawValue: DSColorStage.current.rawValue + 1) ?? .now
            DSColorStage.current = next
            UserDefaults(suiteName: Self.suite)?.set(next.rawValue, forKey: Self.key)
            revision += 1
        }
    }
#endif
