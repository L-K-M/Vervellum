import Foundation

/// Where a reader changes what Vervellum was just complaining about, in words.
///
/// Core writes the sentences that send a reader to their configuration, and both
/// front ends show them: a provider's failure in the thread, the readiness list
/// under an empty thread, the `/model` listing. The two platforms keep that
/// configuration in different places, and Core cannot see which front end is
/// showing. macOS has a Settings window with a Providers pane; Linux has a
/// settings file that is edited by hand, and a Linux reader who is told to open
/// Settings ▸ Providers is sent to a window their platform does not have.
///
/// The split is on the platform rather than injected, because it is a fact about
/// the build and not a setting: no front end can show the other's place, and a
/// parameter threaded through every message would be one more way for two of
/// them to disagree. `#if os(Linux)` is a platform check and imports nothing; the
/// portability rule is about frameworks.
enum SettingsGuidance {

    /// Where providers are added, removed and repaired.
    static let providers: String = {
        #if os(Linux)
        return "settings.json"
        #else
        return "Settings ▸ Providers"
        #endif
    }()

    /// The same place, for a sentence that does not name the pane.
    static let window: String = {
        #if os(Linux)
        return "settings.json"
        #else
        return "Settings"
        #endif
    }()

    /// Page reading being off, and where it is off.
    static let pageReadingOff: String = {
        #if os(Linux)
        return "page reading is off (\"pageReading\" is \"off\" in settings.json)"
        #else
        return "page reading is off in Settings"
        #endif
    }()

    /// How a provider is told to look at attached images.
    static let sendImages: String = {
        #if os(Linux)
        return "Set \"sendsImages\" to true on that provider in settings.json"
        #else
        return "Turn on \"Send images\" for that provider in Settings"
        #endif
    }()
}
