import Foundation
import Testing

/// 설정·시작·로그인·가입 동의·계정 삭제·업데이트 필요 화면이 꺾쇠, 에러 글, 큰 그림 크기, 글꼴, 색을
/// 디자인 시스템 부품과 토큰으로 그리는지 소스(주석 뺌)로 본다(SEO-205). 동작과 문구는 있던 테스트가 본다.
@Suite
struct SettingsStartComponentsSourceTests {
    /// 이 이슈가 맡은 `Features/` 아래 폴더.
    static let folders = ["Settings", "SignIn", "Agreement", "AccountDelete", "Launch"]

    /// SEO-202 때 글꼴을 직접 고르던 맡은 폴더의 파일(`FontSourceTests.baseline`에 있던 6개).
    static let fontFiles = [
        "Chaekmeokja/Features/AccountDelete/DeleteReasonView.swift",
        "Chaekmeokja/Features/Agreement/AgreementView.swift",
        "Chaekmeokja/Features/Launch/UpdateRequiredView.swift",
        "Chaekmeokja/Features/Settings/OpenSourceLicensesView.swift",
        "Chaekmeokja/Features/Settings/SettingsView.swift",
        "Chaekmeokja/Features/SignIn/SignInView.swift",
    ]

    static let settingsPath = "Chaekmeokja/Features/Settings/SettingsView.swift"
    static let signInPath = "Chaekmeokja/Features/SignIn/SignInView.swift"
    static let agreementPath = "Chaekmeokja/Features/Agreement/AgreementView.swift"
    static let updatePath = "Chaekmeokja/Features/Launch/UpdateRequiredView.swift"
    static let tokensPath = "Packages/DesignSystem/Sources/DesignSystem/Tokens"
    static let componentsPath = "Packages/DesignSystem/Sources/DesignSystem/Components"

    /// 글꼴을 직접 고르는 글자(`.font(.footnote)`, `.font(Font.system(…))`).
    static let fontPattern = #"\.font\(\s*(?:\.|Font\.)"#
    /// 색으로 쓴 시스템 계층 색(`.secondary`, `Color.primary`). `.dsSecondary()`, `parts.secondary`는 아니다.
    static let systemColorPattern =
        #"(?<![A-Za-z0-9_])\.(?:primary|secondary)\b|\bColor\.(?:primary|secondary)\b"#

    @Test(
        "SEO-205 V1 맡은 다섯 폴더 .swift(주석 뺌) → \"chevron. 글자 0번, SettingsView에 DSNavRow 1번 이상, AgreementView viewButton 본문에 DSChevron(.forward) 1번·Image(systemName: 0번 / 대조군: 같은 셈이 DSDisclosureRow.swift에서 \"chevron. 글자를 찾음"
    )
    func chevronRowsUseDesignSystem() throws {
        let files = try Self.folderFiles()
        #expect(files.count >= 15, "맡은 폴더 .swift를 읽지 못했다: \(files)")
        var drawn: [String] = []
        for path in files where DSSource.count(of: "\"chevron.", in: try Self.code(path)) > 0 {
            drawn.append(path)
        }
        #expect(drawn.isEmpty, "꺾쇠를 직접 그리는 파일: \(drawn)")

        let settings = DSSource.codeWithoutStrings(try MovedCopy.read(Self.settingsPath))
        #expect(DSSource.wordCount(of: "DSNavRow", in: settings) >= 1)

        let agreement = try Self.code(Self.agreementPath)
        let viewButton = try #require(MovedCopy.block(after: "func viewButton", in: agreement), "func viewButton 없음")
        #expect(DSSource.count(of: "DSChevron(.forward)", in: viewButton) == 1)
        #expect(DSSource.count(of: "Image(systemName:", in: viewButton) == 0)

        // 대조군: 같은 셈이 꺾쇠 부품 안의 심볼 글자는 찾는다.
        let disclosure = try Self.code("\(Self.componentsPath)/DSDisclosureRow.swift")
        #expect(DSSource.count(of: "\"chevron.", in: disclosure) >= 1)
    }

    @Test(
        "SEO-205 V2 SignInView·AgreementView의 model.errorMessage 블록 → DSInlineError( 1번, Text(·DSColor.warning 0번, 파일 전체 DSColor.warning 0번 / 대조군: 같은 셈이 DSInlineError.swift에서 Text(message)와 .warning을 찾음"
    )
    func inlineErrorsUseDesignSystem() throws {
        for path in [Self.signInPath, Self.agreementPath] {
            let source = try Self.code(path)
            let block = try #require(
                MovedCopy.block(after: "model.errorMessage", in: source), "\(path): model.errorMessage 블록 없음")
            #expect(DSSource.callCount(of: "DSInlineError", in: block) == 1, "\(path): \(block)")
            #expect(DSSource.callCount(of: "Text", in: block) == 0, "\(path): \(block)")
            #expect(DSSource.count(of: "DSColor.warning", in: block) == 0, "\(path): \(block)")
            #expect(DSSource.count(of: "DSColor.warning", in: source) == 0, "\(path)")
        }

        // 대조군: 같은 셈이 부품 안에서는 에러 글과 경고 색을 찾는다.
        let inline = try Self.code("\(Self.componentsPath)/DSInlineError.swift")
        #expect(DSSource.count(of: "Text(message)", in: inline) >= 1)
        #expect(DSSource.count(of: ".warning", in: inline) >= 1)
    }

    @Test(
        "SEO-205 V3 SignInView·UpdateRequiredView 큰 그림 → 파일마다 DSSize.heroIcon 1번 이상·숫자 72 0번, SignInView DSIconTile( 식 1개에 size: DSSize.heroIcon / 대조군: 같은 셈이 DSSpacing.swift의 heroIcon 줄에서 72를 찾음"
    )
    func heroIconsUseSizeToken() throws {
        for path in [Self.signInPath, Self.updatePath] {
            let source = DSSource.codeWithoutStrings(try MovedCopy.read(path))
            #expect(DSSource.count(of: "DSSize.heroIcon", in: source) >= 1, "\(path)")
            #expect(DSSource.regexCount(of: Self.number72Pattern, in: source) == 0, "\(path)")
            #expect(DSSource.callCount(of: "DSIconTile", in: source) >= 1, "\(path)")
        }

        let tiles = MovedCopy.calls(named: "DSIconTile", in: try Self.code(Self.signInPath))
        #expect(tiles.count == 1, "\(tiles)")
        #expect(tiles.allSatisfy { DSSource.regexCount(of: #"\bsize:\s*DSSize\.heroIcon\b"#, in: $0) == 1 }, "\(tiles)")

        // 대조군: 같은 셈이 크기 토큰 정의의 72는 찾는다.
        let spacing = DSSource.codeWithoutStrings(try MovedCopy.read("\(Self.tokensPath)/DSSpacing.swift"))
        #expect(DSSource.regexCount(of: #"heroIcon: CGFloat = "# + Self.number72Pattern, in: spacing) == 1)
    }

    @Test(
        "SEO-205 V4 맡은 다섯 폴더 .swift(주석 뺌) → .font(. 0번, 글꼴을 고르던 6개 파일(DeleteReason·Agreement·UpdateRequired·OpenSourceLicenses·Settings·SignIn)마다 .dsTextStyle( 1번 이상 / 대조군: 같은 셈이 DSTextStyle.swift에서 .font(.를 찾음"
    )
    func fontsUseTextStyles() throws {
        let files = try Self.folderFiles()
        #expect(files.count >= 15, "맡은 폴더 .swift를 읽지 못했다: \(files)")
        for file in Self.fontFiles {
            #expect(files.contains(file), "\(file) 없음")
        }

        var direct: [String] = []
        for path in files {
            let found = DSSource.regexCount(
                of: Self.fontPattern, in: DSSource.codeWithoutStrings(try MovedCopy.read(path)))
            if found != 0 { direct.append("\(path): \(found)") }
        }
        #expect(direct.isEmpty, "글꼴을 직접 고르는 곳: \(direct)")

        for path in Self.fontFiles {
            let source = DSSource.codeWithoutStrings(try MovedCopy.read(path))
            #expect(DSSource.count(of: ".dsTextStyle(", in: source) >= 1, "\(path)")
        }

        // 대조군: 같은 셈이 글자 역할을 정의하는 곳의 글꼴 지정은 찾는다.
        let textStyle = DSSource.codeWithoutStrings(try MovedCopy.read("\(Self.tokensPath)/DSTextStyle.swift"))
        #expect(DSSource.regexCount(of: Self.fontPattern, in: textStyle) >= 1)
        #expect(DSSource.regexCount(of: Self.fontPattern, in: ".font(.footnote) .font(Font.system(size: 3))") == 2)
    }

    @Test(
        "SEO-205 V5 맡은 다섯 폴더 .swift(주석 뺌) → 색 .primary·.secondary·Color.primary·Color.secondary 0번, SettingsView 알림 시간 줄은 isTimeRowEnabled ? DSColor. : DSColor. / 대조군: 같은 셈이 x ? .primary : .secondary에서 2개, .dsSecondary()·parts.secondary에서 0개"
    )
    func systemColorsUseTokens() throws {
        let files = try Self.folderFiles()
        #expect(files.count >= 15, "맡은 폴더 .swift를 읽지 못했다: \(files)")
        var system: [String] = []
        for path in files {
            let source = DSSource.codeWithoutStrings(try MovedCopy.read(path))
            let found = DSSource.regexCount(of: Self.systemColorPattern, in: source)
            if found != 0 { system.append("\(path): \(found)") }
        }
        #expect(system.isEmpty, "시스템 색을 쓰는 곳: \(system)")

        let settings = DSSource.codeWithoutStrings(try MovedCopy.read(Self.settingsPath))
        let timeRow = #"isTimeRowEnabled\s*\?\s*DSColor\.[A-Za-z]+\s*:\s*DSColor\.[A-Za-z]+"#
        #expect(DSSource.regexCount(of: timeRow, in: settings) >= 1)

        // 대조군: 같은 셈이 시스템 색은 찾고 이름 안의 글자는 세지 않는다.
        let sample = ".foregroundStyle(x ? .primary : .secondary) .dsSecondary() parts.secondary DSColor.secondary"
        #expect(DSSource.regexCount(of: Self.systemColorPattern, in: sample) == 2)
        #expect(DSSource.regexCount(of: Self.systemColorPattern, in: "Color.secondary") == 1)
    }

    @Test(
        "SEO-205 V6 DSColor.swift·앱·Gallery 소스(주석·문자열 뺌) → logoBackground 0번, SignInView DSIconTile( 식에 background: DSColor.brand 1번 / 대조군: 같은 셈이 DSColor.swift에서 launchBackground와 brand를 1번 이상 찾음"
    )
    func logoBackgroundTokenIsGone() throws {
        let colors = DSSource.codeWithoutStrings(try MovedCopy.read("\(Self.tokensPath)/DSColor.swift"))
        #expect(DSSource.wordCount(of: "logoBackground", in: colors) == 0)

        var users: [String] = []
        for folder in ["Chaekmeokja", "Packages/DesignSystem/Sources/DesignSystem/Gallery"] {
            for path in try MovedCopy.swiftFiles(in: folder) {
                let source = DSSource.codeWithoutStrings(try MovedCopy.read(path))
                if DSSource.wordCount(of: "logoBackground", in: source) > 0 { users.append(path) }
            }
        }
        #expect(users.isEmpty, "logoBackground를 쓰는 파일: \(users)")

        let tiles = MovedCopy.calls(named: "DSIconTile", in: try Self.code(Self.signInPath))
        #expect(tiles.count == 1, "\(tiles)")
        #expect(
            tiles.allSatisfy { DSSource.regexCount(of: #"\bbackground:\s*DSColor\.brand\b"#, in: $0) == 1 }, "\(tiles)")

        // 대조군: 같은 셈이 남은 앱 에셋 색과 브랜드 색은 찾는다.
        #expect(DSSource.wordCount(of: "launchBackground", in: colors) >= 1)
        #expect(DSSource.wordCount(of: "brand", in: colors) >= 1)
    }

    // MARK: - 소스 읽기

    /// 앞뒤가 숫자나 이름 글자가 아닌 72(`heroIcon = 72`, `size: 72`). `172`, `0.72`, `x72`는 아니다.
    static let number72Pattern = #"(?<![A-Za-z0-9_.])72(?![0-9.])"#

    /// 맡은 다섯 폴더의 `.swift`(`ios/` 기준 경로).
    static func folderFiles() throws -> [String] {
        var files: [String] = []
        for folder in folders {
            let found = try MovedCopy.swiftFiles(in: "Chaekmeokja/Features/\(folder)")
            #expect(!found.isEmpty, "\(folder)/ 아래 .swift 없음")
            files += found
        }
        return files
    }

    /// 주석을 뺀 코드(문자열은 둠).
    static func code(_ path: String) throws -> String {
        DSSource.code(try MovedCopy.read(path))
    }
}
