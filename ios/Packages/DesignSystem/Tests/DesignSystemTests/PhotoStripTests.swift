import DesignSystem
import SwiftUI
import Testing

/// 되짚어 보기 맨 위 사진 띠(SEO-229).
@MainActor
@Suite
struct PhotoStripTests {
    private typealias Strip = PhotoStrip<Color>

    @Test(
        "SEO-229 V12 PhotoStrip 상태 표시 → 다 읽음 checkmark·brand, 읽는 중 ellipsis·inkTertiary, 못 읽음 exclamationmark·warning, 올리는 중 arrow.up·inkTertiary"
    )
    func statusBadges() {
        #expect(Strip.Status.done.symbol == "checkmark")
        #expect(Strip.Status.done.color == .brand)
        #expect(Strip.Status.reading.symbol == "ellipsis")
        #expect(Strip.Status.reading.color == .inkTertiary)
        #expect(Strip.Status.unreadable.symbol == "exclamationmark")
        #expect(Strip.Status.unreadable.color == .warning)
        #expect(Strip.Status.uploading.symbol == "arrow.up")
        #expect(Strip.Status.uploading.color == .inkTertiary)
    }

    @Test(
        "SEO-229 V13 PhotoStrip 칸 4개 → 칸마다 44×58, 모서리 7, 오른쪽 아래 표시는 그 상태 것, 읽는 값은 넘긴 문구. 지금 사진만 brand 2pt 테와 선택됨, 나머지는 테 없음(0)"
    )
    func cellParts() {
        let strip = PhotoStrip(
            items: [
                Strip.Item(id: "ph_1", status: .done, isCurrent: false, accessibilityLabel: "1번째 사진, 다 읽음"),
                Strip.Item(id: "ph_2", status: .unreadable, isCurrent: true, accessibilityLabel: "2번째 사진, 못 읽음"),
                Strip.Item(id: "ph_3", status: .reading, isCurrent: false, accessibilityLabel: "3번째 사진, 읽는 중"),
                Strip.Item(
                    id: "upload-1", status: .uploading, isCurrent: false, isEnabled: false,
                    accessibilityLabel: "4번째 사진, 올리는 중"),
            ],
            onSelect: { _ in },
            thumbnail: { _ in Color.gray }
        )

        let cells = strip.cells
        #expect(cells.map(\.id) == ["ph_1", "ph_2", "ph_3", "upload-1"])
        for cell in cells {
            #expect(cell.size == CGSize(width: 44, height: 58), "\(cell.id)")
            #expect(cell.cornerRadius == 7, "\(cell.id)")
        }
        #expect(cells.map(\.badgeSymbol) == ["checkmark", "exclamationmark", "ellipsis", "arrow.up"])
        #expect(cells.map(\.badgeColor) == [.brand, .warning, .inkTertiary, .inkTertiary])
        #expect(
            cells.map(\.accessibilityLabel) == [
                "1번째 사진, 다 읽음", "2번째 사진, 못 읽음", "3번째 사진, 읽는 중", "4번째 사진, 올리는 중",
            ])
        #expect(cells.map(\.isSelected) == [false, true, false, false])
        #expect(cells.map(\.borderColor) == [nil, .brand, nil, nil])
        #expect(cells.map(\.borderWidth) == [0, 2, 0, 0])
    }

    @Test(
        "SEO-229 V14 PhotoStrip 칸 누르기 → 그 칸 id로 onSelect 1번. 대조군: isEnabled false인 올리는 중 칸은 누를 수 없음(tap.isEnabled false), 켜진 칸은 true"
    )
    func tapSelectsEnabledCell() {
        var selected: [String] = []
        let strip = PhotoStrip(
            items: [
                Strip.Item(id: "ph_1", status: .done, isCurrent: true, accessibilityLabel: "1번째 사진, 다 읽음"),
                Strip.Item(id: "ph_2", status: .done, isCurrent: false, accessibilityLabel: "2번째 사진, 다 읽음"),
                Strip.Item(
                    id: "upload-1", status: .uploading, isCurrent: false, isEnabled: false,
                    accessibilityLabel: "3번째 사진, 올리는 중"),
            ],
            onSelect: { selected.append($0) },
            thumbnail: { _ in Color.gray }
        )

        let cells = strip.cells
        #expect(cells.map(\.tap.isEnabled) == [true, true, false])

        cells[1].tap.perform()

        #expect(selected == ["ph_2"])
    }
}
