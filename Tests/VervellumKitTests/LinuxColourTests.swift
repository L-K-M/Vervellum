#if os(Linux)
import CGtk
import XCTest
@testable import VervellumKit

final class LinuxColourTests: XCTestCase {

    /// WCAG AA for body text, on the window backgrounds of Adwaita and Yaru.
    func testEveryColourReadsOnItsBackground() throws {
        let cases: [(PangoMarkup.Colours, [String])] = [
            (.light, ["#f6f5f4", "#fafafa", "#ffffff"]),
            (.dark, ["#353535", "#2c2c2c", "#242424"]),
        ]
        for (colours, backgrounds) in cases {
            for background in backgrounds {
                for colour in colours.all {
                    let ratio = try contrast(colour, background)
                    XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(colour) on \(background)")
                }
            }
        }
    }

    /// The portal's `Read` answers `(<<uint32 1>>)` and its signal carries `(s, s, <uint32 1>)`.
    func testTheColourSchemeIsReadThroughAnyDepthOfVariant() throws {
        for text in ["(<<uint32 1>>,)", "(<uint32 1>,)"] {
            let reply = try XCTUnwrap(g_variant_parse(nil, text, nil, nil, nil))
            defer { g_variant_unref(reply) }
            XCTAssertEqual(DesktopColourScheme.scheme(at: 0, of: reply), 1, text)
        }
        let other = try XCTUnwrap(g_variant_parse(nil, "(<'dark'>,)", nil, nil, nil))
        defer { g_variant_unref(other) }
        XCTAssertNil(DesktopColourScheme.scheme(at: 0, of: other))
        XCTAssertNil(DesktopColourScheme.scheme(at: 5, of: other))
    }

    private func contrast(_ first: String, _ second: String) throws -> Double {
        let lights = try [first, second].map(luminance).sorted()
        return (lights[1] + 0.05) / (lights[0] + 0.05)
    }

    private func luminance(_ hex: String) throws -> Double {
        let colour = try XCTUnwrap(ThemeColor(hex: hex))
        func linear(_ value: Double) -> Double {
            value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(colour.red) + 0.7152 * linear(colour.green) + 0.0722 * linear(colour.blue)
    }
}

extension LinuxPanelLifecycleTests {

    /// The panel picks its colours while it is being built, before the window is shown.
    func testTheThemeIsKnownBeforeTheWindowIsShown() throws {
        guard try requireDisplay() else { return }

        let settings = try XCTUnwrap(gtk_settings_get_default())
        let light = try XCTUnwrap(gtk_window_new())
        defer { gtk_window_destroy(vv_window(light)) }
        XCTAssertFalse(GTK.hasDarkTheme(light))

        vv_settings_prefer_dark(settings)
        defer { gtk_settings_reset_property(settings, "gtk-application-prefer-dark-theme") }
        let dark = try XCTUnwrap(gtk_window_new())
        defer { gtk_window_destroy(vv_window(dark)) }
        XCTAssertTrue(GTK.hasDarkTheme(dark))
    }
}
#endif
