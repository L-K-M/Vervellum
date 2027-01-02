#if os(Linux)
import CGtk
import XCTest
@testable import VervellumKit

extension LinuxPanelLifecycleTests {

    /// The panel leaves Return and Escape to the input method from the first composed
    /// character until the empty string that ends the composition.
    func testTheComposerReportsTheTextBeingComposed() throws {
        guard try requireDisplay() else { return }

        let view = GTK.textView()
        _ = g_object_ref_sink(view)
        defer { g_object_unref(view) }
        var reported: [String] = []
        GTK.onPreeditChanged(view) { reported.append($0) }

        vv_test_emit_preedit(view, "にほ")
        vv_test_emit_preedit(view, "")

        XCTAssertEqual(reported, ["にほ", ""])
    }
}
#endif
