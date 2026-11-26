import Foundation
import Testing

@Suite
struct CopySourceRulesTests {
    @Test(
        "SEO-156 V4 Features/ 아래 .swift(SignIn·Push 빼고)의 주석 밖 문자열 글자 → 한글이 든 것은 예외 목록 밖 0개 / 대조군: 예외인 SignIn 폴더에는 한글 글자가 있음"
    )
    func noHangulLiteralsOutsideAllowlist() throws {
        let features = CopySupport.featuresURL
        let files = try CopySupport.swiftFiles(under: features)
        #expect(files.count >= 20, "Features/ 아래 .swift를 읽지 못했다: \(files.count)개")

        var offenders: [String] = []
        var signInHangul: [String] = []
        for path in files {
            let source = try String(contentsOfFile: features.appendingPathComponent(path).path, encoding: .utf8)
            let literals = CopySupport.literals(in: source)
            if path.hasPrefix("SignIn/") {
                signInHangul += literals.map(\.text).filter(CopySupport.hasHangul)
            }
            guard !CopySupport.isExemptFolder(path) else { continue }
            let allowed = CopySupport.allowed(in: path)
            for literal in literals where CopySupport.hasHangul(literal.text) && !allowed.contains(literal.text) {
                offenders.append("\(path): \(literal.text)")
            }
        }
        #expect(offenders.isEmpty, "카탈로그 밖 한글 글자 \(offenders.count)개: \(offenders)")

        // 대조군: 예외 폴더가 실제로 무언가를 뺀다
        #expect(!signInHangul.isEmpty)
    }

    @Test(
        "SEO-156 V5 Features/ 아래 .swift(SignIn·Push 빼고)의 Text(\"…\") 글자 → 한글이 없어도 예외 목록 밖 0개 (사용자 데이터는 Text(verbatim:))"
    )
    func noTextLiteralsOutsideAllowlist() throws {
        let features = CopySupport.featuresURL
        let files = try CopySupport.swiftFiles(under: features)
        #expect(files.count >= 20, "Features/ 아래 .swift를 읽지 못했다: \(files.count)개")

        var offenders: [String] = []
        for path in files where !CopySupport.isExemptFolder(path) {
            let source = try String(contentsOfFile: features.appendingPathComponent(path).path, encoding: .utf8)
            let allowed = CopySupport.allowed(in: path)
            for literal in CopySupport.literals(in: source)
            where literal.isTextArgument && !allowed.contains(literal.text) {
                offenders.append("\(path): Text(\"\(literal.text)\")")
            }
        }
        #expect(offenders.isEmpty, "Text(\"…\") \(offenders.count)개: \(offenders)")
    }

    @Test(
        "SEO-156 V6 검사 함수 → Text(\"안녕\"), \"책 \\(n)권\", 문자열 안 //, Text(\"영어\")는 위반 / 주석 속 글자, Text(verbatim:), Text(.key), 예외 목록 글자는 위반 아님"
    )
    func checkerControls() {
        let none: Set<String> = []
        #expect(CopySupport.violations(in: #"Text("안녕")"#, allowed: none) == ["안녕"])
        #expect(CopySupport.violations(in: #"let a = "책 \(n)권""#, allowed: none) == [#"책 \(n)권"#])
        #expect(CopySupport.violations(in: #"let u = "https://예시""#, allowed: none) == ["https://예시"])
        #expect(CopySupport.violations(in: #"Text("Chaekmeokja")"#, allowed: none) == ["Chaekmeokja"])
        #expect(CopySupport.violations(in: #"let n = "\(x ? "한 권" : "")""#, allowed: none).contains("한 권"))

        #expect(CopySupport.violations(in: #"// "주석 속 글자""#, allowed: none).isEmpty)
        #expect(CopySupport.violations(in: #"/// "문서 주석 글자""#, allowed: none).isEmpty)
        #expect(CopySupport.violations(in: #"let a = 1  // "줄 끝 주석""#, allowed: none).isEmpty)
        #expect(CopySupport.violations(in: "Text(verbatim: title)", allowed: none).isEmpty)
        #expect(CopySupport.violations(in: "Text(.libraryTitle)", allowed: none).isEmpty)
        #expect(CopySupport.violations(in: #"dsText("id")"#, allowed: none).isEmpty)
        #expect(CopySupport.violations(in: #"Button("취소")"#, allowed: ["취소"]).isEmpty)
    }
}
