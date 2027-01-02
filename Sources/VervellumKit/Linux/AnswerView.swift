#if os(Linux)
import CGtk

/// An answer as one widget per Markdown block.
///
/// One label cannot do this: Pango has no hanging indent for a wrapped list item, no
/// surface behind code and no columns for a table. Separate widgets also keep streaming
/// cheap. Ten times a second the answer arrives again with a little more at the end, and
/// only the blocks that changed are touched, where a single label lays out everything.
///
/// What it costs is a selection that spans blocks, which is why a finished answer has a
/// Copy button.
final class AnswerView {

    let widget: GTK.Widget

    private let onLink: (String) -> Bool
    private var sources: [Source] = []
    private var rows: [Row] = []

    /// One block on screen. `label` is the widget that holds the block's text, for a block
    /// that can grow in place; a table and a rule are replaced instead.
    private struct Row {
        var kind: MarkdownParser.Block.Kind
        var text: String
        var widget: GTK.Widget
        var label: GTK.Widget?
    }

    private static let itemIndent: Int32 = 18
    private static let markerWidth: Int32 = 20
    private static let blockGap: Int32 = 10
    private static let itemGap: Int32 = 4
    /// More columns than this leave too little width for each in a panel; see `table`.
    private static let maximumColumns = 3

    private let palette: PangoMarkup.Palette

    init(palette: PangoMarkup.Palette = .light, onLink: @escaping (String) -> Bool) {
        self.palette = palette
        self.onLink = onLink
        widget = GTK.verticalBox()
    }

    /// Shows `markdown`, keeping every leading block that is the same as before.
    func show(_ markdown: String, sources: [Source]) {
        let blocks = MarkdownParser.parse(markdown)
        // A citation's link and tooltip come from its source, so new sources change blocks
        // whose text did not.
        if sources != self.sources {
            self.sources = sources
            removeRows(from: 0)
        }

        var kept = 0
        while kept < min(rows.count, blocks.count),
              rows[kept].kind == blocks[kept].kind, rows[kept].text == blocks[kept].text { kept += 1 }

        if kept == rows.count - 1, kept < blocks.count,
           rows[kept].kind == blocks[kept].kind, let label = rows[kept].label {
            GTK.setMarkup(label, PangoMarkup.block(blocks[kept], sources: sources, palette: palette))
            rows[kept].text = blocks[kept].text
            kept += 1
        }
        removeRows(from: kept)
        for block in blocks[kept...] { append(block) }
    }

    private func removeRows(from index: Int) {
        for row in rows[index...] { gtk_box_remove(vv_box(widget), row.widget) }
        rows.removeSubrange(index...)
    }

    private func append(_ block: MarkdownParser.Block) {
        var row = makeRow(block)
        if let previous = rows.last {
            let gap = previous.kind.isListItem && block.kind.isListItem ? Self.itemGap : Self.blockGap
            gtk_widget_set_margin_top(row.widget, gap)
        }
        row.kind = block.kind
        row.text = block.text
        rows.append(row)
        GTK.append(widget, row.widget)
    }

    // MARK: Blocks

    private func makeRow(_ block: MarkdownParser.Block) -> Row {
        switch block.kind {
        case .paragraph, .heading:
            return labelled(block)
        case .bullet(let depth):
            return listItem(block, marker: "•", depth: depth)
        case .ordered(let number, let depth):
            return listItem(block, marker: "\(number).", depth: depth)
        case .quote:
            return labelled(block, style: "answer-quote")
        case .code:
            return labelled(block, style: "answer-code")
        case .rule:
            return Row(kind: block.kind, text: "", widget: gtk_separator_new(GTK_ORIENTATION_HORIZONTAL))
        case .table(let headers, let rows):
            return Row(kind: block.kind, text: "", widget: table(headers, rows: rows))
        }
    }

    private func label(_ markup: String) -> GTK.Widget {
        let label = GTK.markupLabel(markup)
        GTK.onLinkActivated(label, onLink)
        return label
    }

    private func labelled(_ block: MarkdownParser.Block, style: String? = nil) -> Row {
        let label = label(PangoMarkup.block(block, sources: sources, palette: palette))
        if let style { GTK.addStyle(label, style) }
        return Row(kind: block.kind, text: block.text, widget: label, label: label)
    }

    /// The marker stands in its own column, so a wrapped line starts under the text.
    private func listItem(_ block: MarkdownParser.Block, marker: String, depth: Int) -> Row {
        let item = GTK.horizontalBox(spacing: 6)
        gtk_widget_set_margin_start(item, Int32(depth) * Self.itemIndent)
        let bullet = GTK.markupLabel(marker)
        gtk_label_set_selectable(vv_label(bullet), 0)
        gtk_label_set_xalign(vv_label(bullet), 1)
        gtk_widget_set_valign(bullet, GTK_ALIGN_START)
        gtk_widget_set_size_request(bullet, Self.markerWidth, -1)
        GTK.append(item, bullet)

        let text = label(PangoMarkup.block(block, sources: sources, palette: palette))
        gtk_widget_set_hexpand(text, 1)
        GTK.append(item, text)
        return Row(kind: block.kind, text: block.text, widget: item, label: text)
    }

    /// A narrow table as a grid. A wide one keeps the labelled rows, which wrap without
    /// squeezing each column to a few letters.
    private func table(_ headers: [String], rows: [[String]]) -> GTK.Widget {
        guard headers.count <= Self.maximumColumns, !rows.isEmpty else {
            return label(PangoMarkup.table(headers, rows: rows, sources: sources, palette: palette))
        }

        let grid = gtk_grid_new()!
        gtk_grid_set_column_spacing(vv_grid(grid), 16)
        gtk_grid_set_row_spacing(vv_grid(grid), 4)
        for (column, header) in headers.enumerated() {
            let cell = label("<b>" + PangoMarkup.inline(header, sources: sources, palette: palette) + "</b>")
            gtk_grid_attach(vv_grid(grid), cell, Int32(column), 0, 1, 1)
        }
        gtk_grid_attach(vv_grid(grid), gtk_separator_new(GTK_ORIENTATION_HORIZONTAL),
                        0, 1, Int32(headers.count), 1)
        for (line, row) in rows.enumerated() {
            for column in headers.indices where row.indices.contains(column) {
                let cell = label(PangoMarkup.inline(row[column], sources: sources, palette: palette))
                // A cell with only a citation is in smaller type and would sit too high.
                gtk_widget_set_valign(cell, GTK_ALIGN_BASELINE)
                gtk_grid_attach(vv_grid(grid), cell, Int32(column), Int32(line) + 2, 1, 1)
            }
        }
        return grid
    }
}

private extension MarkdownParser.Block.Kind {
    var isListItem: Bool {
        switch self {
        case .bullet, .ordered: return true
        default: return false
        }
    }
}
#endif
