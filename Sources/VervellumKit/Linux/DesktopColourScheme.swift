#if os(Linux)
import CGtk

/// Follows the desktop's light or dark style.
///
/// GNOME's Dark Style switch sets a `color-scheme` preference. Ubuntu changes the GTK
/// theme along with it, Fedora does not, and GTK itself only reads the preference in later
/// releases than the one Ubuntu 24.04 has. Without this the window stays light on a dark
/// desktop. libadwaita does the same job for apps that use it.
///
/// The preference comes from the settings portal, which GNOME, KDE and the Flatpak sandbox
/// all provide. Where there is none, GTK's own theme setting stands.
enum DesktopColourScheme {

    private static let portalName = "org.freedesktop.portal.Desktop"
    private static let portalPath = "/org/freedesktop/portal/desktop"
    private static let settingsInterface = "org.freedesktop.portal.Settings"
    private static let namespace = "org.freedesktop.appearance"
    private static let key = "color-scheme"
    /// The portal's values: 0 is no preference, 1 dark and 2 light.
    private static let prefersDark: UInt32 = 1

    /// Reads the preference now and again whenever it changes, for the life of the process.
    static func follow(over connection: OpaquePointer) {
        g_dbus_connection_signal_subscribe(
            connection, portalName, settingsInterface, "SettingChanged", portalPath,
            namespace, G_DBUS_SIGNAL_FLAGS_NONE,
            { _, _, _, _, _, parameters, _ in
                guard let parameters, DesktopColourScheme.key == DesktopColourScheme.string(at: 1, of: parameters) else { return }
                DesktopColourScheme.adopt(DesktopColourScheme.scheme(at: 2, of: parameters))
            }, nil, nil)

        var arguments: [OpaquePointer?] = [g_variant_new_string(namespace), g_variant_new_string(key)]
        // Asynchronous: the portal may still be starting, and the window must not wait.
        g_dbus_connection_call(
            connection, portalName, portalPath, settingsInterface, "Read",
            g_variant_new_tuple(&arguments, gsize(arguments.count)), nil,
            G_DBUS_CALL_FLAGS_NONE, -1, nil,
            { source, result, _ in
                guard let source, let reply = g_dbus_connection_call_finish(
                    OpaquePointer(source), result, nil) else { return }
                defer { g_variant_unref(reply) }
                DesktopColourScheme.adopt(DesktopColourScheme.scheme(at: 0, of: reply))
            }, nil)
    }

    private static func string(at index: gsize, of tuple: OpaquePointer) -> String? {
        guard g_variant_n_children(tuple) > index,
              let child = g_variant_get_child_value(tuple, index) else { return nil }
        defer { g_variant_unref(child) }
        guard g_variant_classify(child) == G_VARIANT_CLASS_STRING else { return nil }
        return g_variant_get_string(child, nil).map { String(cString: $0) }
    }

    /// The number inside a tuple's variant. `Read` wraps it in two and the signal in one.
    static func scheme(at index: gsize, of tuple: OpaquePointer) -> UInt32? {
        guard g_variant_n_children(tuple) > index,
              var value = g_variant_get_child_value(tuple, index) else { return nil }
        defer { g_variant_unref(value) }
        while g_variant_classify(value) == G_VARIANT_CLASS_VARIANT {
            guard let inner = g_variant_get_variant(value) else { return nil }
            g_variant_unref(value)
            value = inner
        }
        guard g_variant_classify(value) == G_VARIANT_CLASS_UINT32 else { return nil }
        return g_variant_get_uint32(value)
    }

    private static func adopt(_ scheme: UInt32?) {
        guard let scheme, let settings = gtk_settings_get_default() else { return }
        if scheme == prefersDark {
            vv_settings_prefer_dark(settings)
        } else {
            // Back to the user's own GTK setting, not to light: theirs may be dark.
            gtk_settings_reset_property(settings, "gtk-application-prefer-dark-theme")
        }
    }
}
#endif
