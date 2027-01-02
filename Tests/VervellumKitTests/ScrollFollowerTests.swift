#if os(Linux)
import CGtk
import Foundation
import XCTest
@testable import VervellumKit

extension LinuxPanelLifecycleTests {

    private static let lines = (1...60).map { "Line \($0)" }.joined(separator: "\n")
    private static let layoutTimeout: TimeInterval = 5

    /// Each growth is larger than the window, which is what left the old idle-based
    /// scroll behind: it ran before the layout and then read as "scrolled up".
    func testGrowingContentStaysAtTheEndUntilTheReaderScrollsAway() throws {
        guard try requireDisplay() else { return }

        let window = try XCTUnwrap(gtk_window_new())
        defer { gtk_window_destroy(vv_window(window)) }
        gtk_window_set_default_size(vv_window(window), 300, 200)
        let box = GTK.verticalBox()
        let scroller = GTK.scrolled(box)
        gtk_window_set_child(vv_window(window), scroller)
        let follower = ScrollFollower(scroller, turns: box)
        gtk_window_present(vv_window(window))

        for _ in 1...3 {
            try grow(box, in: scroller)
            XCTAssertTrue(GTK.isScrolledToBottom(scroller))
            XCTAssertTrue(follower.isFollowing)
        }

        let adjustment = try XCTUnwrap(gtk_scrolled_window_get_vadjustment(vv_scrolled(scroller)))
        gtk_adjustment_set_value(adjustment, 10)
        XCTAssertFalse(follower.isFollowing)
        try grow(box, in: scroller)
        XCTAssertEqual(gtk_adjustment_get_value(adjustment), 10, "a reader who scrolled up stays put")

        GTK.scrollToBottom(scroller)
        XCTAssertTrue(follower.isFollowing, "returning to the end follows again")

        follower.openAtLastTurn()
        try grow(box, in: scroller)
        while g_main_context_iteration(nil, 0) != 0 {}
        let last = try XCTUnwrap(gtk_widget_get_last_child(box))
        XCTAssertEqual(gtk_adjustment_get_value(adjustment), GTK.top(of: last, in: box), accuracy: 1)
        GTK.scrollToBottom(scroller)

        follower.isPaused = true
        gtk_adjustment_set_value(adjustment, 10)
        XCTAssertTrue(follower.isFollowing, "scrolling the history list is not leaving the thread")
    }

    /// Adds a screenful and runs the main loop until it has been laid out.
    private func grow(_ box: GTK.Widget, in scroller: GTK.Widget) throws {
        let adjustment = try XCTUnwrap(gtk_scrolled_window_get_vadjustment(vv_scrolled(scroller)))
        let before = gtk_adjustment_get_upper(adjustment)
        GTK.append(box, GTK.markupLabel(Self.lines))

        let deadline = Date().addingTimeInterval(Self.layoutTimeout)
        while gtk_adjustment_get_upper(adjustment) <= before, Date() < deadline {
            g_main_context_iteration(nil, 0)
        }
        XCTAssertGreaterThan(gtk_adjustment_get_upper(adjustment), before, "the growth was never laid out")
    }
}
#endif
