import DesignSystem
import Foundation
import Testing

/// `Components/`의 파일마다 컴포넌트 보기에 칸 묶음이 있는지 본다(SEO-134). 손으로 적은 목록을 쓰지 않는다.
@MainActor
@Suite
struct ComponentGalleryCoverageTests {
    @Test("SEO-134 V3 Components 폴더의 파일마다 컴포넌트 보기에 칸이 있는 묶음이 있다")
    func everyComponentFileHasSection() throws {
        let files = try Self.componentFiles()
        #expect(files.count >= 13, "컴포넌트 파일: \(files)")
        #expect(files.contains("SentenceCard"), "컴포넌트 파일: \(files)")
        #expect(Self.missing(files: files, in: ComponentGallery.sections) == [])
    }

    @Test("SEO-134 V3 컴포넌트 보기에 없는 컴포넌트 파일을 하나 더하면 갤러리 검사가 실패한다")
    func extraFileIsCaught() throws {
        let files = try Self.componentFiles()
        #expect(Self.missing(files: files + ["NewComponent"], in: ComponentGallery.sections) == ["NewComponent"])
    }

    /// 칸이 있는 묶음을 갖지 않은 파일 이름.
    private static func missing(files: [String], in sections: [ComponentGallery.Section]) -> [String] {
        let covered = Set(sections.filter { !$0.cells.isEmpty }.map(\.file))
        return files.filter { !covered.contains($0) }
    }

    /// `Sources/DesignSystem/Components/`의 `.swift` 파일 이름(확장자 없이), 이름순.
    private static func componentFiles() throws -> [String] {
        let components = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // DesignSystemTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // 패키지 루트
            .appendingPathComponent("Sources/DesignSystem/Components", isDirectory: true)
        let names = try FileManager.default.contentsOfDirectory(atPath: components.path)
        return names.filter { $0.hasSuffix(".swift") }.map { String($0.dropLast(".swift".count)) }.sorted()
    }
}
