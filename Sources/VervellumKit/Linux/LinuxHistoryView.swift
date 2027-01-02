#if os(Linux)
import Foundation
import CGtk

/// Keep the search field and scroller alive while detached sessions publish
/// updates. Only rebuild rows when something visible in the list changes.
final class LinuxHistoryView {
    let widget = GTK.verticalBox(spacing: 8)
    let scroller: GTK.Widget
    let search = GTK.searchEntry("Search questions, answers and sources")
    let rows = GTK.verticalBox(spacing: 4)
    private let summary = GTK.interfaceLabel("")
    private let notice = GTK.interfaceLabel("")
    private let deleteAll: GTK.Widget
    private let archive: ThreadArchive
    private let onOpen: (ResearchThread) -> Void
    private let onDelete: (UUID) -> Void
    private var snapshots: [HistoryRowSnapshot] = []
    private var controls: [UUID: (open: GTK.Widget, delete: GTK.Widget)] = [:]
    private var visible = false

    init(archive: ThreadArchive, onOpen: @escaping (ResearchThread) -> Void,
         onDelete: @escaping (UUID) -> Void, onDeleteAll: @escaping () -> Void,
         onBack: @escaping () -> Void) {
        self.archive = archive
        self.onOpen = onOpen
        self.onDelete = onDelete
        scroller = GTK.scrolled(rows)
        deleteAll = GTK.button("Delete all…", onDeleteAll)
        GTK.margins(widget, 12)
        GTK.append(widget, search)
        let bar = GTK.horizontalBox(spacing: 8)
        gtk_widget_set_hexpand(summary, 1)
        GTK.append(bar, summary)
        GTK.append(bar, deleteAll)
        GTK.append(widget, bar)
        GTK.append(widget, notice)
        GTK.append(widget, scroller)
        GTK.onSignal(UnsafeMutableRawPointer(search), "search-changed") { [weak self] in self?.refresh() }
        GTK.onSignal(UnsafeMutableRawPointer(search), "activate") { [weak self] in
            guard let self, self.visible,
                  let thread = self.archive.library.search(GTK.entryText(self.search)).first else { return }
            self.onOpen(thread)
        }
        GTK.onSignal(UnsafeMutableRawPointer(search), "stop-search") { [weak self] in
            guard let self, self.visible else { return }
            if !self.handleEscape() { onBack() }
        }
    }

    func show() {
        visible = true
        gtk_widget_set_visible(widget, 1)
        gtk_widget_set_visible(notice, 0)
        refresh()
        focusSearch()
        if let adjustment = gtk_scrolled_window_get_vadjustment(vv_scrolled(scroller)) {
            gtk_adjustment_set_value(adjustment, gtk_adjustment_get_lower(adjustment))
        }
    }

    func hide() {
        visible = false
        gtk_widget_set_visible(widget, 0)
        GTK.setEntryText(search, "")
    }

    func showNotice(_ message: String) {
        GTK.setMarkup(notice, GTK.escape(message))
        gtk_widget_set_visible(notice, 1)
    }

    func focusSearch() { gtk_widget_grab_focus(search) }

    func handleEscape() -> Bool {
        guard !GTK.entryText(search).isEmpty else { return false }
        GTK.setEntryText(search, "")
        refresh()
        focusSearch()
        return true
    }

    func refresh() {
        guard visible else { return }
        let query = GTK.entryText(search)
        let total = archive.library.threads.count
        let matches = archive.library.search(query)
        let current = Self.historyRowSnapshots(matches)
        let status = archive.isHistoryEnabled
            ? Self.historySummary(total: total, matching: matches.count, query: query)
            : "History is off. New questions are not saved."
        GTK.setMarkup(summary, GTK.escape(status))
        gtk_widget_set_visible(deleteAll, total > 0 ? 1 : 0)
        guard current != snapshots else { return }

        // A removed control should hand focus to its neighbour. Never move
        // focus away from the field when a search or a live run updates rows.
        // is_focus also sees GTK's saved focus in an inactive window.
        let focused = snapshots.enumerated().compactMap { index, item -> (Int, UUID, Bool)? in
            guard let pair = controls[item.id] else { return nil }
            if gtk_widget_is_focus(pair.open) != 0 { return (index, item.id, false) }
            if gtk_widget_is_focus(pair.delete) != 0 { return (index, item.id, true) }
            return nil
        }.first
        GTK.removeAllChildren(of: rows)
        controls.removeAll()
        snapshots = current
        for snapshot in current { append(snapshot) }
        if let (index, id, deleting) = focused {
            guard !current.isEmpty else { focusSearch(); return }
            let next = controls[id] ?? controls[current[min(index, current.count - 1)].id]
            if let next { gtk_widget_grab_focus(deleting ? next.delete : next.open) }
        }
    }

    private func append(_ item: HistoryRowSnapshot) {
        let row = GTK.horizontalBox(spacing: 6)
        let count = "\(item.turnCount) turn\(item.turnCount == 1 ? "" : "s")"
        let label = GTK.interfaceLabel("\(GTK.escape(item.title))\n<small>\(count) · \(GTK.escape(item.age))</small>")
        let id = item.id
        let open = GTK.button(content: label) { [weak self] in
            // The answer can change without changing the row. Resolve the ID now.
            guard let self, let thread = self.archive.library.threads.first(where: { $0.id == id }) else { return }
            self.onOpen(thread)
        }
        GTK.setAccessibleLabel("Open thread \(item.title), \(count), \(item.age)", on: open)
        gtk_widget_set_hexpand(open, 1)
        GTK.addStyle(open, "flat")
        let delete = GTK.iconButton("user-trash-symbolic",
                                    label: LinuxPanel.historyDeletionLabel(for: item.title)) { [weak self] in
            self?.onDelete(id)
        }
        GTK.append(row, open)
        GTK.append(row, delete)
        GTK.append(rows, row)
        controls[id] = (open, delete)
    }

    struct HistoryRowSnapshot: Equatable {
        let id: UUID
        let title: String
        let turnCount: Int
        let age: String
    }

    static func historyRowSnapshots(_ threads: [ResearchThread]) -> [HistoryRowSnapshot] {
        threads.map {
            HistoryRowSnapshot(id: $0.id, title: $0.title, turnCount: $0.turns.count,
                               age: Formatting.relativeDate($0.updatedAt))
        }
    }

    static func historySummary(total: Int, matching: Int, query: String) -> String {
        guard total > 0 else { return "No saved threads yet. Ask something." }
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else {
            return "\(total) saved thread\(total == 1 ? "" : "s")"
        }
        guard matching > 0 else { return "No threads match “\(needle)”." }
        return "\(matching) of \(total) thread\(total == 1 ? "" : "s")"
    }
}
#endif
