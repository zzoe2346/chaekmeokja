import Foundation
import Testing

/// DesignSystem `Components/`가 화면 문구를 갖지 않고, 문구 검사가 그 폴더도 보며, 앱이 쓰지 않는 컴포넌트가 없는지 본다(SEO-172).
@Suite
struct DesignSystemCopySourceTests {
    /// 디자인 시스템에 먼저 두고 아직 화면에 쓰지 않은 부품(SEO-202). SEO-203, SEO-204, SEO-205가 화면에 쓰며 뺀다.
    /// 목록은 줄기만 한다(SEO-202 V21).
    /// 예외: `SentenceCard`는 문장 탭이 `SentenceRow`로 옮기며(SEO-203) 화면에서 빠졌다. 문장 하나만 크게 보이는 자리에 쓸 때 뺀다.
    static let pendingAdoption: Set<String> = []

    @Test(
        "SEO-172 V4 DesignSystem Components 아래 .swift의 주석 밖 문자열 글자 → 한글이 든 것 0개 / 대조군: 같은 셈이 Gallery의 ComponentGallery.swift 견본에서는 한글 글자를 찾음"
    )
    func componentsHaveNoHangulLiterals() throws {
        let components = DSSource.componentsURL
        let files = try CopySupport.swiftFiles(under: components)
        #expect(files.count >= 14, "Components/ 아래 .swift를 읽지 못했다: \(files)")

        var offenders: [String] = []
        for path in files {
            let source = try String(contentsOfFile: components.appendingPathComponent(path).path, encoding: .utf8)
            for literal in CopySupport.literals(in: source) where CopySupport.hasHangul(literal.text) {
                offenders.append("\(path): \(literal.text)")
            }
        }
        #expect(offenders.isEmpty, "Components/의 한글 글자 \(offenders.count)개: \(offenders)")

        // 대조군: 같은 셈이 견본(Gallery/)에서는 한글을 찾는다.
        let gallery = try String(
            contentsOf: DSSource.galleryURL.appendingPathComponent("ComponentGallery.swift"), encoding: .utf8)
        let galleryHangul = CopySupport.literals(in: gallery).map(\.text).filter(CopySupport.hasHangul)
        #expect(galleryHangul.count >= 10, "Gallery 견본 한글 글자: \(galleryHangul.count)개")
    }

    @Test(
        "SEO-172 V5 문구 검사(SEO-156 V4·V5 꼴)를 DesignSystem Components 아래 .swift에 돌림 → 한글 글자와 Text 첫 인자 글자 위반 0개 / 대조군: 같은 검사가 Gallery 견본과 Text 나누기 표본에서는 위반을 찾음"
    )
    func copyCheckCoversComponents() throws {
        let components = DSSource.componentsURL
        let files = try CopySupport.swiftFiles(under: components)
        #expect(files.count >= 14, "Components/ 아래 .swift를 읽지 못했다: \(files)")
        #expect(files.contains("SelectRow.swift"), "Components/ 파일: \(files)")

        var offenders: [String] = []
        for path in files {
            let source = try String(contentsOfFile: components.appendingPathComponent(path).path, encoding: .utf8)
            for text in CopySupport.violations(in: source, allowed: []) {
                offenders.append("\(path): \(text)")
            }
        }
        #expect(offenders.isEmpty, "Components/ 문구 위반 \(offenders.count)개: \(offenders)")

        // 대조군: 같은 검사가 견본과 표본에서는 위반을 찾는다.
        let gallery = try String(
            contentsOf: DSSource.galleryURL.appendingPathComponent("ComponentGallery.swift"), encoding: .utf8)
        #expect(!CopySupport.violations(in: gallery, allowed: []).isEmpty)
        #expect(CopySupport.violations(in: #"Text("나누기").font(.footnote)"#, allowed: []) == ["나누기"])
        #expect(CopySupport.violations(in: #"Label(copy.split, systemImage: "scissors")"#, allowed: []).isEmpty)
    }

    @Test(
        "SEO-172 V6 Components의 public struct 이름: View마다 → ios/Chaekmeokja 소스(DebugOnly 빼고, 주석과 문자열 글자 뺌)에 1번 이상, 또는 Components 안에서 정의 말고 1번 이상, 안 쓰인 것 0개 / 대조군: 찾은 public View 14개 이상이고 SelectRow와 DSIconTile을 포함"
    )
    func everyPublicComponentIsUsed() throws {
        let components = DSSource.componentsURL
        let files = try CopySupport.swiftFiles(under: components)
        var names: [String] = []
        // 다른 부품 안에서 쓰여도 쓰인 것이다(DSToast는 화면이 `.dsToast`로 띄운다). 정의 한 번은 뺀다.
        var componentCode = ""
        for path in files {
            let source = try String(contentsOfFile: components.appendingPathComponent(path).path, encoding: .utf8)
            names += DSSource.publicViewNames(in: source)
            componentCode += DSSource.codeWithoutStrings(source) + "\n"
        }
        #expect(names.count >= 14, "찾은 public View: \(names)")
        #expect(names.contains("SelectRow"), "찾은 public View: \(names)")
        #expect(names.contains("DSIconTile"), "찾은 public View: \(names)")

        let app = DSSource.appURL
        let appFiles = try CopySupport.swiftFiles(under: app).filter { !$0.hasPrefix("DebugOnly/") }
        #expect(appFiles.count >= 50, "앱 소스를 읽지 못했다: \(appFiles.count)개")
        var appCode = ""
        for path in appFiles {
            let source = try String(contentsOfFile: app.appendingPathComponent(path).path, encoding: .utf8)
            appCode += DSSource.codeWithoutStrings(source) + "\n"
        }

        let unused = names.filter { name in
            !Self.pendingAdoption.contains(name) && DSSource.wordCount(of: name, in: appCode) == 0
                && DSSource.wordCount(of: name, in: componentCode) <= 1
        }
        #expect(unused.isEmpty, "앱이 쓰지 않는 DS 컴포넌트: \(unused)")
    }

    @Test(
        "SEO-202 V21 pendingAdoption의 이름은 모두 Components의 public View이고 앱 소스에 아직 0번(화면에 쓰면 목록에서 뺀다). 대조군: 같은 셈이 앱이 쓰는 SelectRow는 1번 이상 찾음"
    )
    func pendingAdoptionOnlyShrinks() throws {
        let components = DSSource.componentsURL
        var names: [String] = []
        for path in try CopySupport.swiftFiles(under: components) {
            let source = try String(contentsOfFile: components.appendingPathComponent(path).path, encoding: .utf8)
            names += DSSource.publicViewNames(in: source)
        }

        let app = DSSource.appURL
        var appCode = ""
        for path in try CopySupport.swiftFiles(under: app).filter({ !$0.hasPrefix("DebugOnly/") }) {
            let source = try String(contentsOfFile: app.appendingPathComponent(path).path, encoding: .utf8)
            appCode += DSSource.codeWithoutStrings(source) + "\n"
        }

        for name in Self.pendingAdoption.sorted() {
            #expect(names.contains(name), "\(name)은 Components의 public View가 아니다")
            #expect(DSSource.wordCount(of: name, in: appCode) == 0, "\(name)을 앱이 쓴다. 목록에서 뺄 것")
        }
        // 대조군: 같은 셈이 앱이 쓰는 컴포넌트는 찾는다.
        #expect(DSSource.wordCount(of: "SelectRow", in: appCode) >= 1)
    }

    @Test(
        "SEO-172 V7 검사 도우미 대조군 → public struct Foo<T: View>: View와 public struct Bar: View는 찾고 public struct Parts와 ButtonStyle은 찾지 않음, 주석과 문자열 속 이름은 세지 않음"
    )
    func helperControls() {
        let declarations = """
            public struct Foo<T: View>: View {
                public struct Parts {
                }
            }
            public struct Bar: View {}
            public struct Baz: ButtonStyle {}
            // public struct Commented: View {}
            """
        #expect(DSSource.publicViewNames(in: declarations) == ["Foo", "Bar"])

        let usage = DSSource.codeWithoutStrings(
            """
            let a = "SelectRow"  // SelectRow
            /* SelectRow */
            MySentenceCard(row: row)
            SentenceCard(text: text)
            """)
        #expect(DSSource.wordCount(of: "SelectRow", in: usage) == 0)
        #expect(DSSource.wordCount(of: "SentenceCard", in: usage) == 1)
        #expect(DSSource.callCount(of: "SentenceCard", in: usage) == 1)
    }
}
