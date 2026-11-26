import Foundation

/// SEO-156 문구 테스트(`CopyCatalogTests`, `CopySourceRulesTests`, `CopyRulesTests`)가 같이 쓰는 도우미.
/// 앱 소스와 String Catalog를 디스크에서 읽는다(시뮬레이터는 Mac의 파일을 볼 수 있다).
enum CopySupport {
    // MARK: - 경로

    static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    static var catalogURL: URL {
        iosRoot.appendingPathComponent("Chaekmeokja/Resources/Localizable.xcstrings")
    }

    static var featuresURL: URL {
        iosRoot.appendingPathComponent("Chaekmeokja/Features")
    }

    /// `root` 아래 모든 `.swift`의 `root` 기준 경로(예: `SignIn/SignInModel.swift`).
    static func swiftFiles(under root: URL) throws -> [String] {
        let rootPath = root.resolvingSymlinksInPath().path + "/"
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else {
            return []
        }
        var result: [String] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let path = url.resolvingSymlinksInPath().path
            guard path.hasPrefix(rootPath) else { continue }
            result.append(String(path.dropFirst(rootPath.count)))
        }
        return result.sorted()
    }

    // MARK: - 카탈로그

    struct Catalog {
        let sourceLanguage: String?
        /// 키 → `ko`의 모든 값(복수형 변형 포함). `ko`가 없으면 빈 배열.
        let koValues: [String: [String]]
    }

    static func loadCatalog() throws -> Catalog {
        let data = try Data(contentsOf: catalogURL)
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let strings = json["strings"] as? [String: Any]
        else {
            throw CatalogError.badShape
        }
        var koValues: [String: [String]] = [:]
        for (key, entry) in strings {
            let ko = ((entry as? [String: Any])?["localizations"] as? [String: Any])?["ko"]
            koValues[key] = stringUnitValues(in: ko)
        }
        return Catalog(sourceLanguage: json["sourceLanguage"] as? String, koValues: koValues)
    }

    enum CatalogError: Error {
        case badShape
    }

    private static func stringUnitValues(in node: Any?) -> [String] {
        guard let dict = node as? [String: Any] else { return [] }
        if let unit = dict["stringUnit"] as? [String: Any], let value = unit["value"] as? String {
            return [value]
        }
        return dict.keys.sorted().flatMap { stringUnitValues(in: dict[$0]) }
    }

    /// 점으로 나눈 lowerCamel 조각 둘 이상(`error.network`, `library.emptyTitle`).
    static func isKeyShape(_ key: String) -> Bool {
        key.range(of: #"^[a-z][a-zA-Z0-9]*(\.[a-z][a-zA-Z0-9]*)+$"#, options: .regularExpression) != nil
    }

    static func hasHangul(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            (0xAC00...0xD7A3).contains(scalar.value)
                || (0x1100...0x11FF).contains(scalar.value)
                || (0x3130...0x318F).contains(scalar.value)
        }
    }

    // MARK: - 문구 규칙 (ios.md)

    /// `text`가 어긴 규칙 이름들. 비어 있으면 통과.
    static func copyRuleViolations(_ text: String) -> [String] {
        var broken: [String] = []
        if text.contains("습니다") || text.contains("십시오") {
            broken.append("해요체")
        }
        if text.contains("·") {
            broken.append("중앙점")
        }
        if text.contains("!") || text.contains("！") {
            broken.append("느낌표")
        }
        if text.trimmingCharacters(in: .whitespacesAndNewlines) == "확인" {
            broken.append("확인 버튼")
        }
        return broken
    }

    // MARK: - 소스의 문자열 글자

    struct SourceLiteral: Equatable {
        /// 소스에 적힌 따옴표 안 글자 그대로(보간 `\(n)` 포함).
        let text: String
        /// `Text("…")`의 첫 인자로 바로 쓰였는지.
        let isTextArgument: Bool
    }

    /// 주석(`//`, `///`, 줄 끝 `//`, `/* */`)을 뺀 코드의 문자열 글자. 문자열 안의 `//`는 주석이 아니다.
    /// 보간 안에 든 문자열도 따로 돌려준다.
    static func literals(in source: String) -> [SourceLiteral] {
        var scanner = LiteralScanner(Array(source))
        _ = scanner.scanCode(from: 0, insideInterpolation: false)
        return scanner.found
    }

    /// 예외 목록 밖에서 한글이 든 글자, 또는 `Text("…")`에 바로 쓴 글자.
    static func violations(in source: String, allowed: Set<String>) -> [String] {
        literals(in: source)
            .filter { hasHangul($0.text) || $0.isTextArgument }
            .map(\.text)
            .filter { !allowed.contains($0) }
    }

    private struct LiteralScanner {
        let chars: [Character]
        var found: [SourceLiteral] = []

        init(_ chars: [Character]) {
            self.chars = chars
        }

        private func at(_ index: Int, _ text: String) -> Bool {
            let needle = Array(text)
            guard index >= 0, index + needle.count <= chars.count else { return false }
            return Array(chars[index..<index + needle.count]) == needle
        }

        /// 코드를 읽는다. 보간 안이면 짝 없는 `)`의 위치를, 아니면 끝 위치를 돌려준다.
        mutating func scanCode(from start: Int, insideInterpolation: Bool) -> Int {
            var index = start
            var depth = 0
            while index < chars.count {
                if at(index, "//") {
                    while index < chars.count, chars[index] != "\n" { index += 1 }
                } else if at(index, "/*") {
                    index += 2
                    while index < chars.count, !at(index, "*/") { index += 1 }
                    index += 2
                } else if chars[index] == "#" || chars[index] == "\"" {
                    var hashes = 0
                    while index + hashes < chars.count, chars[index + hashes] == "#" { hashes += 1 }
                    if index + hashes < chars.count, chars[index + hashes] == "\"" {
                        index = scanString(quoteAt: index + hashes, hashes: hashes)
                    } else {
                        index += max(hashes, 1)
                    }
                } else if chars[index] == "(" {
                    depth += 1
                    index += 1
                } else if chars[index] == ")" {
                    if insideInterpolation, depth == 0 { return index }
                    depth -= 1
                    index += 1
                } else {
                    index += 1
                }
            }
            return index
        }

        /// `quoteAt`의 `"`(앞에 `#`이 `hashes`개)에서 시작하는 문자열을 읽고 끝 다음 위치를 돌려준다.
        private mutating func scanString(quoteAt quote: Int, hashes: Int) -> Int {
            let literalStart = quote - hashes
            let isTextArgument =
                at(literalStart - 5, "Text(")
                && (literalStart - 6 < 0 || !Self.isIdentifierChar(chars[literalStart - 6]))
            let multiline = at(quote, "\"\"\"")
            let closing = (multiline ? "\"\"\"" : "\"") + String(repeating: "#", count: hashes)
            let escape = "\\" + String(repeating: "#", count: hashes)
            var index = quote + (multiline ? 3 : 1)
            var text = ""
            while index < chars.count {
                if at(index, closing) {
                    index += closing.count
                    break
                }
                if at(index, escape) {
                    let afterEscape = index + escape.count
                    if afterEscape < chars.count, chars[afterEscape] == "(" {
                        let end = scanCode(from: afterEscape + 1, insideInterpolation: true)
                        let stop = min(end + 1, chars.count)
                        text += String(chars[index..<stop])
                        index = stop
                        continue
                    }
                    let stop = min(afterEscape + 1, chars.count)
                    text += String(chars[index..<stop])
                    index = stop
                    continue
                }
                if !multiline, chars[index] == "\n" { break }
                text.append(chars[index])
                index += 1
            }
            found.append(SourceLiteral(text: text, isTextArgument: isTextArgument))
            return index
        }

        private static func isIdentifierChar(_ char: Character) -> Bool {
            char.isLetter || char.isNumber || char == "_"
        }
    }

    // MARK: - 예외 목록

    /// 기존 테스트가 소스 글자를 세어 판정하므로 소스에 그대로 남는 글자(`Features/` 기준 경로, 소스에 적힌 글자 그대로).
    /// `SignIn/`·`Push/` 폴더는 통째로 예외라 여기 없다.
    static let allowlist: [(file: String, text: String)] = [
        ("AccountDelete/DeleteReasonView.swift", "계정 지우기"),
        ("AccountDelete/DeleteReasonView.swift", "계정을 지우면 남긴 문장, 찍은 사진, 해보기가 모두 지워지고 되돌릴 수 없어요"),
        ("AccountDelete/DeleteReasonView.swift", "바로 로그인이 끊기고, 7일 안에 모든 기록이 지워져요"),
        ("AccountDelete/DeleteReasonView.swift", "취소"),
        ("AccountDelete/DeleteReasonView.swift", "계속"),
        ("AccountDelete/DeleteReasonView.swift", "계정을 지울까요?"),
        ("AccountDelete/DeleteReasonView.swift", "지우기"),
        ("ActionDetail/ActionDetailEditSheet.swift", "해보기 고치기"),
        ("ActionDetail/ActionDetailEditSheet.swift", "취소"),
        ("ActionDetail/ActionDetailEditSheet.swift", "고친 내용을 버릴까요?"),
        ("ActionDetail/ActionDetailEditSheet.swift", "고친 내용 버리기"),
        ("ActionDetail/ActionDetailModel.swift", "이 해보기를 찾지 못했어요"),
        ("ActionDetail/ActionDetailView.swift", "더 보기"),
        ("ActionDetail/ActionDetailView.swift", "해보기 고치기"),
        ("ActionDetail/ActionDetailView.swift", "해보기 지우기"),
        ("ActionDetail/ActionDetailView.swift", "이 해보기를 지울까요?"),
        ("ActionDetail/ActionDetailView.swift", "해볼 것과 해본 것 목록에서 빠져요"),
        ("ActionSuggest/ActionEditSheet.swift", "고친 내용을 버릴까요?"),
        ("ActionSuggest/ActionEditSheet.swift", "고친 내용 버리기"),
        ("ActionSuggest/ActionSuggestView.swift", "닫기"),
        ("ActionSuggest/ActionSuggestView.swift", "건너뛰기"),
        ("Actions/ActionListModel.swift", "아직 해볼 것이 없어요"),
        ("Actions/ActionListView.swift", "서재로 가기"),
        ("Actions/ActionListView.swift", "지우기"),
        ("Actions/ActionListView.swift", "닫기"),
        ("Agreement/AgreementView.swift", "취소"),
        ("Agreement/AgreementView.swift", "올리는 중인 사진이 있어요"),
        ("Agreement/AgreementView.swift", "책먹자를 쓰려면 아래 내용에 동의해 주세요"),
        ("Agreement/AgreementView.swift", "모두 동의해요"),
        ("Agreement/AgreementView.swift", "이용약관에 동의해요"),
        ("Agreement/AgreementView.swift", "필수"),
        ("Agreement/AgreementView.swift", "이용약관 보기"),
        ("Agreement/AgreementView.swift", "개인정보 처리방침에 동의해요"),
        ("Agreement/AgreementView.swift", "개인정보 처리방침 보기"),
        ("BookDetail/BookDetailModel.swift", "이 책을 찾지 못했어요"),
        ("BookDetail/BookDetailView.swift", "더 보기"),
        ("BookDetail/BookDetailView.swift", "접기"),
        ("BookDetail/BookEditSheet.swift", "취소"),
        ("BookDetail/BookEditSheet.swift", "고친 내용을 버릴까요?"),
        ("BookDetail/BookEditSheet.swift", "고친 내용 버리기"),
        ("BookPicker/BookPickerSheet.swift", "책 추가"),
        ("BookPicker/BookPickerSheet.swift", "닫기"),
        ("Capture/CaptureModel.swift", "사진을 저장하지 못함"),
        ("Capture/CaptureView.swift", "설정 열기"),
        ("Capture/CaptureView.swift", "카메라를 켤 수 없어요"),
        ("Capture/CaptureView.swift", "다시 해 보기"),
        ("Capture/CaptureView.swift", "닫기"),
        ("Capture/CaptureView.swift", "완료"),
        ("Guide/GuideSheet.swift", "닫기"),
        ("Guide/GuideSheet.swift", #"4장 중 \(page + 1)번째"#),
        ("HighlightDetail/HighlightDetailView.swift", "문장"),
        ("HighlightDetail/HighlightDetailView.swift", "더 보기"),
        ("HighlightDetail/HighlightDetailView.swift", "문장 고치기"),
        ("HighlightDetail/HighlightDetailView.swift", "쪽수 고치기"),
        ("HighlightDetail/HighlightEditSheet.swift", "문장 고치기"),
        ("HighlightDetail/HighlightEditSheet.swift", "취소"),
        ("HighlightDetail/HighlightEditSheet.swift", "고친 내용을 버릴까요?"),
        ("HighlightDetail/HighlightEditSheet.swift", "고친 내용 버리기"),
        ("HighlightDetail/PhotoViewer.swift", "닫기"),
        ("Launch/LaunchFailedView.swift", "연결하지 못했어요"),
        ("Launch/LaunchFailedView.swift", "잠시 뒤에 다시 해 주세요"),
        ("Launch/LaunchFailedView.swift", "다시 해 보기"),
        ("Launch/UpdateRequiredView.swift", "이 버전은 더 이상 쓸 수 없어요. 남긴 문장과 해보기는 그대로 있어요"),
        ("Library/BookAddView.swift", "책 추가"),
        ("Library/BookAddView.swift", "닫기"),
        ("Library/BookAddView.swift", "적은 내용을 버릴까요?"),
        ("Library/BookAddView.swift", "추가하고 독서 시작"),
        ("Library/LibraryModel.swift", #"\(remaining)장 보기"#),
        ("Library/LibraryModel.swift", "마치기만 남음"),
        ("Library/LibraryModel.swift", "추가하고 독서 시작"),
        ("Library/LibraryView.swift", "가이드"),
        ("Library/LibraryView.swift", "설정"),
        ("Library/LibraryView.swift", "컴포넌트 보기"),
        ("Library/LibraryView.swift", "접기"),
        ("Library/LibraryView.swift", "그 책으로 독서 시작"),
        ("MySentences/BookFilterSheet.swift", "닫기"),
        ("MySentences/MySentencesModel.swift", "아직 남긴 문장이 없어요"),
        ("MySentences/MySentencesView.swift", "서재로 가기"),
        ("Reading/ReadingView.swift", "책에 집중해 보세요"),
        ("Reading/ReadingView.swift", "표시한 쪽을 찍어 두세요"),
        ("Reading/ReadingView.swift", "끝나면 문장을 뽑아 정리해요"),
        ("Review/ReviewView.swift", "닫기"),
        ("Review/ReviewView.swift", "사진을 올리고 있어요"),
        ("Review/ReviewView.swift", "소화 중이에요"),
        ("Review/ReviewView.swift", #"이 페이지의 다른 문장 \(photo.otherSentenceCount)개 더 보기"#),
        ("Review/ReviewView.swift", "이 사진에서 남길 문장에서 빠져요"),
        ("Review/ReviewView.swift", "나누기"),
        ("Review/ReviewView.swift", "묶기"),
        ("Review/ReviewView.swift", "접기"),
        ("Review/ReviewView.swift", "직접 입력"),
        ("Review/ReviewView.swift", "문장 고치기"),
        ("Review/ReviewView.swift", "고친 내용을 버릴까요?"),
        ("Review/ReviewView.swift", "고친 내용 버리기"),
        ("ReviewCard/ReviewCardView.swift", "닫기"),
        ("Settings/SettingsView.swift", "설정"),
        ("Settings/SettingsView.swift", "오늘의 문장 알림 받기"),
        ("Settings/SettingsView.swift", "오늘의 문장 알림"),
        ("Settings/SettingsView.swift", "다시 로그인하면 남긴 문장을 그대로 볼 수 있어요"),
        ("Settings/SettingsView.swift", "계정 지우기"),
        ("Shared/ErrorText.swift", "인터넷에 연결되어 있지 않아요"),
    ]

    /// 예외 목록 가운데 화면 문구가 아닌 것.
    static let notScreenCopy: [(file: String, text: String)] = [
        // 로그 메시지. 화면에 나오지 않는다.
        ("Capture/CaptureModel.swift", "사진을 저장하지 못함"),
        // `#if DEBUG` 개발용 링크. 출시 앱에 없다.
        ("Library/LibraryView.swift", "컴포넌트 보기"),
    ]

    static func allowed(in file: String) -> Set<String> {
        Set(allowlist.filter { $0.file == file }.map(\.text))
    }

    /// 예외 목록 가운데 화면 문구(문구 규칙 검사 대상).
    static var allowlistScreenCopy: [(file: String, text: String)] {
        allowlist.filter { entry in
            !notScreenCopy.contains { $0.file == entry.file && $0.text == entry.text }
        }
    }

    static func isExemptFolder(_ path: String) -> Bool {
        path.hasPrefix("SignIn/") || path.hasPrefix("Push/")
    }
}
