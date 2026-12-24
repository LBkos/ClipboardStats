import Foundation
import Observation

/// Keep the prepared sections until the list or normalized query actually changes.
@MainActor
@Observable
final class ClipboardSearch {
    private(set) var sections: ClipboardSections? = ClipboardSections()
    @ObservationIgnored private var all = ClipboardSections()
    @ObservationIgnored private var term = ""
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var index: ClipboardSearchIndex?

    func setItems(_ items: [ClipItem]) {
        all = ClipboardSections(items)
        update(all, term: term)
    }

    func setQuery(_ query: String) {
        let value = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard value != term else { return }
        term = value
        update(all, term: term)
    }

    deinit { task?.cancel() }

    private func update(_ all: ClipboardSections, term: String) {
        task?.cancel()
        guard !term.isEmpty, !all.isEmpty else {
            // Drop the normalized copies when the search field or history is cleared.
            index = nil
            sections = all
            return
        }
        let worker = index ?? ClipboardSearchIndex()
        index = worker
        sections = nil
        task = Task { @MainActor [weak self] in
            guard !Task.isCancelled,
                  let result = try? await worker.search(all, term: term),
                  !Task.isCancelled else { return }
            self?.sections = result
        }
    }
}
