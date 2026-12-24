import Carbon.HIToolbox
import Testing
@testable import ClipboardStats

struct ClipboardNavigationTests {
    @Test func arrowsCrossThePinnedBoundaryAndStopAtEachEnd() {
        let first = ClipItem(kind: .text, text: "pin", pinned: true)
        let second = ClipItem(kind: .image)
        let rows = ClipboardSections([second, first])
        var navigation = ClipboardNavigation()
        #expect(navigation.handle(.down, sections: rows, editing: true) == .handled)
        #expect(navigation.selectedID == first.id)
        #expect(navigation.handle(.up, sections: rows, editing: false) == .handled)
        #expect(navigation.selectedID == first.id)
        #expect(navigation.handle(.down, sections: rows, editing: false) == .handled)
        #expect(navigation.handle(.down, sections: rows, editing: false, repeating: true) == .handled)
        #expect(navigation.selectedID == second.id)
        #expect(navigation.handle(.enter, sections: rows, editing: false) == .copy(second))
        #expect(navigation.handle(.enter, sections: rows, editing: false, repeating: true) == .handled)
        #expect(navigation.handle(.up, sections: rows, editing: false) == .handled)
        #expect(navigation.selectedID == first.id)
    }

    @Test func editingPreservesSpacesAndShortcuts() {
        let item = ClipItem(kind: .text, text: "search words")
        let rows = ClipboardSections([item])
        var navigation = ClipboardNavigation()
        #expect(navigation.handle(.down, sections: rows, editing: true) == .handled)
        #expect(navigation.handle(.space, sections: rows, editing: true) == .passThrough)
        #expect(navigation.preview == nil)
        #expect(ClipboardNavigation.Key(code: UInt16(kVK_Space), modifiers: .command) == nil)
        #expect(ClipboardNavigation.Key(code: UInt16(kVK_DownArrow), modifiers: .shift) == nil)
        #expect(ClipboardNavigation.Key(code: UInt16(kVK_ANSI_KeypadEnter)) == .enter)
    }

    @Test func previewUsesFullContentAndRestoresSelection() {
        let large = ClipItem(kind: .text, text: String(repeating: "abc", count: 100_000))
        for item in [large, ClipItem(kind: .image)] {
            var navigation = ClipboardNavigation()
            let rows = ClipboardSections([item])
            #expect(navigation.handle(.up, sections: rows, editing: true) == .handled)
            #expect(navigation.handle(.space, sections: rows, editing: false) == .handled)
            #expect(navigation.preview == item)
            #expect(navigation.handle(.space, sections: rows, editing: false, repeating: true) == .handled)
            #expect(navigation.preview == item)
            #expect(navigation.handle(.escape, sections: rows, editing: false) == .handled)
            #expect(navigation.preview == nil)
            #expect(navigation.selectedID == item.id)
            #expect(navigation.handle(.escape, sections: rows, editing: false) == .passThrough)
            navigation.showPreview(item)
            #expect(navigation.handle(.space, sections: rows, editing: false) == .handled)
            #expect(navigation.preview == nil)
        }
    }

    @Test func staleOrEmptySelectionCannotCopyAnotherItem() {
        var navigation = ClipboardNavigation()
        let item = ClipItem(kind: .files, files: ["/sample"])
        let rows = ClipboardSections([item])
        #expect(navigation.handle(.enter, sections: nil, editing: true) == .passThrough)
        #expect(navigation.handle(.down, sections: ClipboardSections(), editing: true) == .passThrough)
        navigation.showPreview(ClipItem(kind: .image))
        #expect(navigation.handle(.enter, sections: rows, editing: false) == .handled)
        navigation.reset()
        #expect(navigation.preview == nil && navigation.selectedID == nil)
        #expect(navigation.handle(.enter, sections: rows, editing: true) == .copy(item))
        navigation.showPreview(item)
        #expect(navigation.preview == nil)
    }
}
