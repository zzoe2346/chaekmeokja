import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 서버 에러 코드마다 앱 문구가 표(`ErrorText`) 한 곳에 있는지(SEO-174).
/// 코드 목록은 서버 `ErrorCode.java`에서 읽는다.
@Suite
struct ErrorCodeTableTests {
    private static let serverText = "테스트용 서버 문구"
    private static let appValidationText = "입력한 내용을 확인해 주세요"
    private static let retryLater = "잠시 뒤에 다시 해 주세요"

    @Test(
        "SEO-174 V1 ErrorCode.java의 상수 29개 → ServerErrorCode가 rawValue마다 있고 allCases 29개, 이름 집합이 같음. 대조군: 서버에 없는 옛 코드 INTERNAL 뒤 _ERROR와 FAKE_UNKNOWN_CODE는 nil"
    )
    func everyServerCodeHasCase() throws {
        let names = try Self.serverCodeNames()

        #expect(names.count == 29)
        for name in names {
            #expect(ServerErrorCode(rawValue: name) != nil, "\(name)")
        }
        #expect(ServerErrorCode.allCases.count == 29)
        #expect(Set(ServerErrorCode.allCases.map(\.rawValue)) == Set(names))

        // 대조군: 서버에 없는 코드 글자는 표에 없다. 아래 글자는 테스트 폴더에 그대로 두지 않으려고 이어 붙인다.
        #expect(ServerErrorCode(rawValue: "INTERNAL" + "_ERROR") == nil)
        #expect(ServerErrorCode(rawValue: "FAKE_UNKNOWN_CODE") == nil)
    }

    @Test(
        "SEO-174 V2 코드 29개와 화면 칸 없음·각 화면 칸마다 표 entry → text면 빈 문구가 아니고 서버 문구도 아님, VALIDATION_FAILED는 text 입력한 내용을 확인해 주세요"
    )
    func everyEntryIsAppText() throws {
        let screens: [ErrorText.Screen?] = [nil] + ErrorText.Screen.allCases.map { $0 }
        for code in ServerErrorCode.allCases {
            for screen in screens {
                switch ErrorText.entry(for: code, on: screen) {
                case .text(let text):
                    #expect(!text.isEmpty, "\(code.rawValue)")
                    #expect(text != Self.serverText, "\(code.rawValue)")
                case .common:
                    break
                }
            }
        }

        let validation = try #require(ServerErrorCode(rawValue: "VALIDATION_FAILED"))
        #expect(ErrorText.entry(for: validation) == .text(Self.appValidationText))
    }

    @Test(
        "SEO-174 V3 코드 29개 각각 서버 message 테스트용 서버 문구로 message(for:) → 동작·화면 칸이 있든 없든 서버 문구가 아님, 422 VALIDATION_FAILED는 입력한 내용을 확인해 주세요"
    )
    func messageNeverShowsServerText() {
        let screens: [ErrorText.Screen?] = [nil] + ErrorText.Screen.allCases.map { $0 }
        let actions: [ErrorText.Action?] = [nil, .save, .edit, .add, .confirm]
        for code in ServerErrorCode.allCases {
            let error = APIError.server(status: 422, code: code.rawValue, message: Self.serverText)
            for screen in screens {
                for action in actions {
                    let text = ErrorText.message(for: error, failed: action, on: screen)
                    #expect(text != Self.serverText, "\(code.rawValue)")
                    #expect(!text.isEmpty, "\(code.rawValue)")
                }
            }
        }

        let validation = APIError.server(status: 422, code: "VALIDATION_FAILED", message: Self.serverText)
        #expect(ErrorText.message(for: validation) == Self.appValidationText)
        #expect(ErrorText.message(for: validation, failed: .save) == Self.appValidationText)
    }

    @Test(
        "SEO-174 V4 표에 없는 코드 FAKE_UNKNOWN_CODE 422 → 동작이 있어도 잠시 뒤에 다시 해 주세요, 서버 문구 아님. 대조군: 같은 서버 문구의 VALIDATION_FAILED → 입력한 내용을 확인해 주세요"
    )
    func unknownCodeIsRetryLater() {
        let unknown = APIError.server(status: 422, code: "FAKE_UNKNOWN_CODE", message: Self.serverText)

        #expect(ErrorText.message(for: unknown) == Self.retryLater)
        #expect(ErrorText.message(for: unknown, failed: .save) == Self.retryLater)
        #expect(ErrorText.message(for: unknown, failed: .edit) == Self.retryLater)

        // 대조군
        let validation = APIError.server(status: 422, code: "VALIDATION_FAILED", message: Self.serverText)
        #expect(ErrorText.message(for: validation, failed: .edit) == Self.appValidationText)
    }

    // MARK: - 서버 ErrorCode.java 읽기

    /// `ErrorCode.java`의 상수 이름. `NAME(HttpStatus.` 모양의 줄만 센다.
    static func serverCodeNames() throws -> [String] {
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
            .deletingLastPathComponent()  // 저장소
        let file = repoRoot.appendingPathComponent(
            "server/src/main/java/com/chaekmeokja/common/error/ErrorCode.java")
        let text = try String(contentsOf: file, encoding: .utf8)
        let regex = try NSRegularExpression(
            pattern: #"^\s*([A-Z][A-Z0-9_]*)\(HttpStatus\."#, options: [.anchorsMatchLines])
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            Range(match.range(at: 1), in: text).map { String(text[$0]) }
        }
    }
}
