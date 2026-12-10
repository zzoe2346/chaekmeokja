import Foundation
import Testing

@testable import Chaekmeokja

/// 컴포넌트 보기를 서재 왼쪽 위에서 개발 도구 시트로 옮긴 것(SEO-250). 툴바 자리는 화면 모델로 볼 수 없어 소스로 본다.
@Suite
struct DevToolsGallerySourceTests {
    @Test("SEO-250 V8 ScreenCatalog.entries → screen == .gallery 줄 1개 그대로(-screen gallery)")
    func catalogKeepsGalleryEntry() {
        let gallery = ScreenCatalog.entries.filter { $0.screen == .gallery }

        #expect(gallery.count == 1)
        #expect(gallery.first?.arguments == ["-screen", "gallery"])
    }
}
