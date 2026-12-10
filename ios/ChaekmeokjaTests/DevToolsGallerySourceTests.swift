import Foundation
import Testing

@testable import Chaekmeokja

/// 컴포넌트 보기(갤러리)가 화면 카탈로그에 남아 있는지 본다.
@Suite
struct DevToolsGallerySourceTests {
    @Test("SEO-250 V8 ScreenCatalog.entries → screen == .gallery 줄 1개 그대로(-screen gallery)")
    func catalogKeepsGalleryEntry() {
        let gallery = ScreenCatalog.entries.filter { $0.screen == .gallery }

        #expect(gallery.count == 1)
        #expect(gallery.first?.arguments == ["-screen", "gallery"])
    }
}
