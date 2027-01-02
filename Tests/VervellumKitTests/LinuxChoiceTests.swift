#if os(Linux)
import CGtk
import XCTest
@testable import VervellumKit

extension LinuxPanelLifecycleTests {

    func testExactlyOneChoiceIsPressedAndOnlyItsActionRuns() throws {
        guard try requireDisplay() else { return }

        var chosen: [String] = []
        let box = GTK.horizontalBox()
        _ = g_object_ref_sink(box)
        defer { g_object_unref(box) }
        let first = GTK.choice("First", in: nil) { chosen.append("first") }
        let second = GTK.choice("Second", in: first) { chosen.append("second") }
        GTK.append(box, first)
        GTK.append(box, second)

        GTK.choose(first)
        XCTAssertEqual(vv_test_accessible_pressed_matches(first, 1), 1)
        GTK.choose(second)
        GTK.choose(second)

        XCTAssertEqual(vv_test_accessible_pressed_matches(first, 0), 1)
        XCTAssertEqual(vv_test_accessible_pressed_matches(second, 1), 1)
        XCTAssertEqual(chosen, ["first", "second"])
        XCTAssertEqual(gtk_toggle_button_get_active(vv_toggle(first)), 0)
        XCTAssertNotEqual(gtk_toggle_button_get_active(vv_toggle(second)), 0)
    }

    /// Text that is part of the window is neither a tab stop nor something to select.
    func testInterfaceTextTakesNoFocus() throws {
        guard try requireDisplay() else { return }

        let label = GTK.interfaceLabel("Ready")
        _ = g_object_ref_sink(label)
        defer { g_object_unref(label) }
        XCTAssertEqual(gtk_label_get_selectable(vv_label(label)), 0)
        XCTAssertEqual(gtk_widget_get_focusable(label), 0)
    }
}
#endif
