import Foundation
import Testing
@testable import ClipboardStats

@MainActor
struct ClipboardSearchTests {
    @MainActor
    private final class Inputs {
        let search = ClipboardSearch()
        var items: [ClipItem] = [] { didSet { search.setItems(items) } }
        var query = "" { didSet { search.setQuery(query) } }

        func results() async throws -> ClipboardSections {
            let deadline = ContinuousClock.now + .seconds(5)
            while search.sections == nil {
                try #require(ContinuousClock.now < deadline)
                await Task.yield()
            }
            return try #require(search.sections)
        }
    }

    @Test func searchesNamesPathsAndUnicodeTextInDateOrder() async throws {
        let input = Inputs()
        let day = Date(timeIntervalSince1970: 1_000)
        let old = ClipItem(kind: .text, text: "CAFÉ", date: day)
        let recent = ClipItem(kind: .files, files: ["/a", "/Cafe\u{301}/menu"], date: day.addingTimeInterval(1))
        let pinned = ClipItem(kind: .image, date: day, pinned: true, appName: "Café Studio")
        input.items = [old, pinned, recent, ClipItem(kind: .text, text: "other")]
        input.query = "  café\n"
        let matches = try await input.results()
        #expect(matches.pinned.map(\.id) == [pinned.id])
        #expect(matches.recent.map(\.id) == [recent.id, old.id])

        input.query = "café"
        #expect(input.search.sections != nil) // Trimmed query reuses the result.
        input.query = "  "
        #expect(input.search.sections?.recent.count == 3)
    }

    @Test func itemChangesInvalidateMatchesEvenWithSameID() async throws {
        let input = Inputs()
        var item = ClipItem(kind: .text, text: "first")
        input.items = [item]
        input.query = "first"
        let first = try await input.results()
        #expect(first.recent.count == 1)

        item.text = "other"
        input.items = [item]
        let none = try await input.results()
        #expect(none.isEmpty)

        item.pinned = true
        item.appName = "First App"
        input.items = [item]
        let pinned = try await input.results()
        #expect(pinned.pinned == [item])
        #expect(pinned.recent.isEmpty)

        input.items = []
        #expect(input.search.sections?.isEmpty == true)
    }

    @Test func onlyLatestSearchCanPublishResults() async throws {
        let input = Inputs()
        let a = ClipItem(kind: .text, text: "Alpha")
        let b = ClipItem(kind: .text, text: "Beta")
        input.items = [a, b]
        input.query = "alpha"
        input.query = "beta"
        let matches = try await input.results()
        #expect(matches.recent == [b])
        input.query = "missing"
        input.query = ""
        await Task.yield()
        #expect(input.search.sections?.recent.count == 2)
    }

    @Test func cacheBudgetNeverTruncatesSearchableText() async throws {
        let index = ClipboardSearchIndex(maxCachedBytes: 4)
        let item = ClipItem(kind: .text, text: "Full text after the budget")
        let all = ClipboardSections([item])
        let first = try await index.search(all, term: "full")
        let last = try await index.search(all, term: "budget")
        #expect(first.recent == [item])
        #expect(last.recent == [item])
    }

    @Test func searchesFullLengthOfEightyLargeEntries() async throws {
        let text = String(repeating: "AbCd012345", count: 19_998)
        let items = (0..<80).map { ClipItem(kind: .text, text: text + "END-\($0)") }
        let all = ClipboardSections(items)
        let index = ClipboardSearchIndex()
        let start = ContinuousClock.now
        let missing = try await index.search(all, term: "notfound")
        let warm = ContinuousClock.now
        let match = try await index.search(all, term: "end-79")
        let end = ContinuousClock.now
        print("Clipboard search (80 × 200k) cold \(warm - start), cached fields \(end - warm)")
        #expect(missing.isEmpty)
        #expect(match.recent.map(\.id) == [items[79].id])
    }
}
