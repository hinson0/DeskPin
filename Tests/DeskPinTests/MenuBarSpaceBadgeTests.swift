import AppKit
import Testing
@testable import DeskPin

@Suite("Menu bar Space badge formatting")
struct MenuBarSpaceBadgeTests {
    @Test func hidesTitleWhenSpaceIndexIsNilOrNonPositive() {
        #expect(MenuBarSpaceBadge.labelText(for: nil) == nil)
        #expect(MenuBarSpaceBadge.labelText(for: 0) == nil)
        #expect(MenuBarSpaceBadge.labelText(for: -2) == nil)
        #expect(MenuBarSpaceBadge.attributedTitle(for: nil) == nil)
    }

    @Test func formatsPositiveSpaceIndicesWithTabularDigits() throws {
        let label1 = try #require(MenuBarSpaceBadge.labelText(for: 1))
        let label2 = try #require(MenuBarSpaceBadge.labelText(for: 2))
        #expect(label1.hasSuffix("1"))
        #expect(label2.hasSuffix("2"))

        let attributed = try #require(MenuBarSpaceBadge.attributedTitle(for: 3))
        #expect(attributed.string.hasSuffix("3"))
        let font = attributed.attribute(.font, at: 0, effectiveRange: nil) as? NSFont
        #expect(font != nil)
        #expect(font?.pointSize == 12.5)
    }
}
