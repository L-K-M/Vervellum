import XCTest
#if canImport(VervellumKit)
// Linux: the portable code is its own SwiftPM module.
@testable import VervellumKit
#else
// macOS: it is compiled straight into the app target, so there is no separate module.
@testable import Vervellum
#endif

/// The words that send a reader to their configuration, which differ by platform.
final class SettingsGuidanceTests: XCTestCase {

    /// The Linux build has no Settings window, so nothing it shows may send the
    /// reader to one. Before these tokens, a provider failure in the Linux panel
    /// said "Check the endpoint path and model name in Settings ▸ Providers".
    func testNothingTheLinuxBuildShowsNamesASettingsWindow() {
        #if os(Linux)
        let shown = [SettingsGuidance.providers, SettingsGuidance.window,
                     SettingsGuidance.pageReadingOff, SettingsGuidance.sendImages,
                     TurnNotice.linkReadingOff.message, TurnNotice.imagesNotSent.message,
                     ResearchError.notConfigured.message,
                     ComposerCommand.modelListing(ProviderSettings(modelProfiles: [],
                                                                    selectedModelID: nil,
                                                                    searchProfiles: [],
                                                                    selectedSearchID: nil))]
        for text in shown {
            XCTAssertFalse(text.contains("Settings"), text)
            XCTAssertTrue(text.contains("settings.json"), text)
        }
        #endif
    }

    /// The macOS build keeps the window it has.
    func testTheMacBuildNamesItsWindow() {
        #if !os(Linux)
        XCTAssertEqual(SettingsGuidance.providers, "Settings ▸ Providers")
        XCTAssertTrue(TurnNotice.imagesNotSent.message.contains("Turn on \"Send images\""))
        #endif
    }
}
