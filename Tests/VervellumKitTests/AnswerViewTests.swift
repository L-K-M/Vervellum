#if os(Linux)
import CGtk
import XCTest
@testable import VervellumKit

extension LinuxPanelLifecycleTests {

    /// Growth keeps the widgets before it, so a long answer does not lay itself out again
    /// with every snapshot, and ends up the same as the answer drawn in one go.
    func testAGrowingAnswerKeepsItsFinishedBlocks() throws {
        guard try requireDisplay() else { return }

        let answer = "First.\n\n- one\n- two [1]\n\n1. three\n\n> quote\n\n```\ncode\n```\n\n"
            + "| A | B |\n|---|---|\n| 1 | 2 |\n\nLast **bold**."
        let sources = [Source(number: 1, url: "https://a.example/1", title: "A", snippet: "")]
        let grown = AnswerView { _ in true }
        _ = g_object_ref_sink(grown.widget)
        defer { g_object_unref(grown.widget) }

        for end in answer.indices { grown.show(String(answer[..<end]), sources: sources) }
        grown.show(answer, sources: sources)

        let whole = AnswerView { _ in true }
        _ = g_object_ref_sink(whole.widget)
        defer { g_object_unref(whole.widget) }
        whole.show(answer, sources: sources)
        XCTAssertEqual(texts(in: grown.widget), texts(in: whole.widget))
        XCTAssertTrue(texts(in: whole.widget).contains("two [1]"))

        grown.show(answer + " More.", sources: sources)
        let kept = gtk_widget_get_first_child(grown.widget)
        grown.show(answer + " More still.", sources: sources)
        XCTAssertEqual(gtk_widget_get_first_child(grown.widget), kept)
    }

    /// The same words cite different pages once the sources change.
    func testNewSourcesRedrawBlocksWhoseTextDidNotChange() throws {
        guard try requireDisplay() else { return }

        let view = AnswerView { _ in true }
        _ = g_object_ref_sink(view.widget)
        defer { g_object_unref(view.widget) }
        view.show("See [1].", sources: [])
        view.show("See [1].", sources: [Source(number: 1, url: "https://a.example/1", title: "A", snippet: "")])

        let label = try XCTUnwrap(gtk_widget_get_first_child(view.widget))
        XCTAssertTrue(String(cString: gtk_label_get_label(vv_label(label))).contains("https://a.example/1"))
    }

    /// Every label's visible text, depth first.
    private func texts(in widget: GTK.Widget) -> [String] {
        var found: [String] = []
        if vv_test_is_label(widget) != 0 { found.append(String(cString: gtk_label_get_text(vv_label(widget)))) }
        var child = gtk_widget_get_first_child(widget)
        while let current = child {
            found += texts(in: current)
            child = gtk_widget_get_next_sibling(current)
        }
        return found
    }
}
#endif
