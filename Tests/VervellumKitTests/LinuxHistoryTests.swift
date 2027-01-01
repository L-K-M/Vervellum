#if os(Linux)
import CGtk
import XCTest
@testable import VervellumKit

extension LinuxPanelLifecycleTests {

    func testDeletingAThreadAsksFirst() throws {
        guard try requireDisplay() else { return }

        var deletions = 0
        let control = LinuxPanel.deletionControl(title: "Tidal drift") { deletions += 1 }
        _ = g_object_ref_sink(control)
        defer { g_object_unref(control) }
        let ask = try XCTUnwrap(gtk_widget_get_first_child(control))
        let question = try XCTUnwrap(gtk_widget_get_next_sibling(ask))
        let confirm = try XCTUnwrap(gtk_widget_get_first_child(question))
        let keep = try XCTUnwrap(gtk_widget_get_next_sibling(confirm))
        XCTAssertEqual(vv_test_accessible_label_matches(ask, "Delete “Tidal drift”"), 1)

        vv_test_click(ask)
        XCTAssertEqual(deletions, 0, "the first click only asks")
        XCTAssertNotEqual(gtk_widget_get_visible(question), 0)

        vv_test_click(keep)
        XCTAssertEqual(deletions, 0)
        XCTAssertEqual(gtk_widget_get_visible(question), 0)
        XCTAssertNotEqual(gtk_widget_get_visible(ask), 0)

        vv_test_click(ask)
        vv_test_click(confirm)
        XCTAssertEqual(deletions, 1)
    }
}
#endif
