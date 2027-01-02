#if os(Linux)
import Foundation
import CGtk

/// A thin Swift layer over GTK4.
///
/// Every raw C call in the Linux front end goes through this file, on purpose. GObject
/// interop is the part most likely to be wrong, and concentrating it here makes it
/// reviewable and keeps the interface code readable.
///
/// The casts and macro gaps are handled in `Sources/CGtk/shim.h` rather than here.
/// That is not tidiness: Swift represents an *opaque* GTK type (`GtkLabel`,
/// `GtkScrolledWindow`) as `OpaquePointer` and a *complete* one (`GtkWidget`,
/// `GtkWindow`) as `UnsafeMutablePointer<T>`, depending on whether the public header
/// defines the struct. Casting in C means Swift never has to know which is which, and
/// a mistake becomes a C compile error instead of a silent pointer reinterpretation.
enum GTK {

    typealias Widget = UnsafeMutablePointer<GtkWidget>

    // MARK: Signals

    /// Holds a Swift closure for the lifetime of a signal connection.
    ///
    /// A C function pointer cannot capture, so the closure travels as `user_data` and
    /// is unboxed inside the trampoline. The matching `GClosureNotify` is the only hook
    /// that balances the retain when the object is finalised; without it every
    /// connection leaks its closure.
    private final class Box {
        let call: () -> Void
        init(_ call: @escaping () -> Void) { self.call = call }
    }

    private static let releaseBox: GClosureNotify = { data, _ in
        guard let data else { return }
        Unmanaged<Box>.fromOpaque(data).release()
    }

    /// Connects a signal whose handler takes only the instance and the user data —
    /// `GtkButton`'s "clicked", `GApplication`'s "activate", "destroy".
    ///
    /// Only for two-argument signals. Anything else needs its own trampoline with the
    /// exact arity: see `onActionActivated`.
    static func onSignal(_ instance: UnsafeMutableRawPointer, _ name: String,
                         _ handler: @escaping () -> Void) {
        let box = Unmanaged.passRetained(Box(handler)).toOpaque()
        let trampoline: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> Void = { _, data in
            guard let data else { return }
            Unmanaged<Box>.fromOpaque(data).takeUnretainedValue().call()
        }
        vv_connect(instance, name, unsafeBitCast(trampoline, to: GCallback.self), box, releaseBox)
    }

    /// Runs `handler` before the window's default close-request handler.
    ///
    /// The trampoline has the signal's boolean return type. It always returns false so
    /// the default handler still honors `hide-on-close`; this observes the close rather
    /// than replacing it.
    static func onCloseRequest(_ window: Widget, _ handler: @escaping () -> Void) {
        let box = Unmanaged.passRetained(Box(handler)).toOpaque()
        let trampoline: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> gboolean = { _, data in
            guard let data else { return 0 }
            Unmanaged<Box>.fromOpaque(data).takeUnretainedValue().call()
            return 0
        }
        vv_connect(UnsafeMutableRawPointer(window), "close-request",
                   unsafeBitCast(trampoline, to: GCallback.self), box, releaseBox)
    }

    /// Connects `GtkEventControllerKey`'s "key-pressed".
    ///
    /// Separate because the signature differs and because the return value matters:
    /// `true` stops the key reaching the widget underneath, which is how Return sends a
    /// question instead of also inserting a newline.
    static func onKeyPressed(_ controller: UnsafeMutableRawPointer,
                             _ handler: @escaping (_ keyval: UInt32, _ modifiers: UInt32) -> Bool) {
        let box = Unmanaged.passRetained(KeyBox(handler)).toOpaque()
        let trampoline: @convention(c) (UnsafeMutableRawPointer?, guint, guint, GdkModifierType,
                                        UnsafeMutableRawPointer?) -> gboolean = { _, keyval, _, state, data in
            guard let data else { return 0 }
            let handled = Unmanaged<KeyBox>.fromOpaque(data).takeUnretainedValue()
                .call(UInt32(keyval), UInt32(state.rawValue))
            return handled ? 1 : 0
        }
        vv_connect(controller, "key-pressed",
                   unsafeBitCast(trampoline, to: GCallback.self), box, releaseKeyBox)
    }

    /// A paste belongs to the focused editor. Returning to it later does not
    /// restore the old destination, even when the text and selection match.
    static func onPasteTargetLost(_ view: Widget, in window: Widget,
                                  _ handler: @escaping () -> Void) {
        onSignal(UnsafeMutableRawPointer(view), "unmap", handler)
        onNotify(UnsafeMutableRawPointer(window), "focus-widget") {
            if gtk_window_get_focus(vv_window(window)) != view { handler() }
        }
        onNotify(UnsafeMutableRawPointer(window), "is-active") {
            if gtk_window_is_active(vv_window(window)) == 0 { handler() }
        }
    }

    /// Connects `GtkTextView`'s "paste-clipboard" keybinding signal.
    ///
    /// The handler answers whether it claimed the paste. A yes stops the signal before
    /// GTK's default handler — which documentation guarantees runs after handlers added
    /// with `g_signal_connect` — so the asynchronous clipboard read does not race a
    /// second, unredacted insertion. A no leaves the default paste untouched, which is
    /// what the redaction preference's off state requires.
    static func onPasteClipboard(_ widget: Widget, _ handler: @escaping () -> Bool) {
        let box = Unmanaged.passRetained(PasteBox(handler)).toOpaque()
        let trampoline: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> Void = { instance, data in
            guard let instance, let data else { return }
            let claimed = Unmanaged<PasteBox>.fromOpaque(data).takeUnretainedValue().call()
            if claimed { vv_stop_emission(instance, "paste-clipboard") }
        }
        vv_connect(UnsafeMutableRawPointer(widget), "paste-clipboard",
                   unsafeBitCast(trampoline, to: GCallback.self), box, releasePasteBox)
    }

    private final class ShortcutBox {
        let call: () -> Bool
        init(_ call: @escaping () -> Bool) { self.call = call }
    }

    /// Runs `handler` for a key anywhere in `window`, before the focused widget sees it.
    /// Returning false passes the key on.
    ///
    /// GTK matches the key through the keyboard layout, so Control-N is the same key under
    /// a Cyrillic layout as under a Latin one.
    static func onShortcut(_ window: Widget, _ keyval: Int32, _ modifiers: GdkModifierType,
                           _ handler: @escaping () -> Bool) {
        let box = Unmanaged.passRetained(ShortcutBox(handler)).toOpaque()
        let callback: GtkShortcutFunc = { _, _, data in
            guard let data else { return 0 }
            return Unmanaged<ShortcutBox>.fromOpaque(data).takeUnretainedValue().call() ? 1 : 0
        }
        let release: GDestroyNotify = { data in
            guard let data else { return }
            Unmanaged<ShortcutBox>.fromOpaque(data).release()
        }
        let controller = gtk_shortcut_controller_new()!
        gtk_event_controller_set_propagation_phase(controller, GTK_PHASE_CAPTURE)
        // Each call takes ownership of what it is given: the shortcut of its trigger and
        // action, the controller of its shortcut, and the window of its controller.
        vv_shortcut_controller_add(controller, guint(keyval), modifiers, callback, box, release)
        gtk_widget_add_controller(window, controller)
    }

    /// Connects a `GSimpleAction`'s "activate".
    ///
    /// A *separate* function from `onSignal`, and the difference is not cosmetic. That
    /// signal's handler is `(GSimpleAction*, GVariant*, gpointer)` — three arguments,
    /// where a button's "clicked" has two. `GCallback` is `void(*)(void)`, so
    /// `unsafeBitCast` defeats every type check: connecting a two-argument trampoline
    /// here would read the `GVariant*` where the user data should be, and dereference
    /// it as the boxed closure. That is a crash, not a warning.
    static func onActionActivated(_ action: UnsafeMutableRawPointer,
                                  _ handler: @escaping () -> Void) {
        let box = Unmanaged.passRetained(Box(handler)).toOpaque()
        let trampoline: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?,
                                        UnsafeMutableRawPointer?) -> Void = { _, _, data in
            guard let data else { return }
            Unmanaged<Box>.fromOpaque(data).takeUnretainedValue().call()
        }
        vv_connect(action, "activate",
                   unsafeBitCast(trampoline, to: GCallback.self), box, releaseBox)
    }

    /// Connects a `GtkLabel`'s "activate-link", which fires when a markup link is
    /// clicked. Returning true suppresses GTK's own handler.
    static func onLinkActivated(_ label: Widget, _ handler: @escaping (String) -> Bool) {
        let box = Unmanaged.passRetained(LinkBox(handler)).toOpaque()
        let trampoline: @convention(c) (UnsafeMutableRawPointer?, UnsafePointer<CChar>?,
                                        UnsafeMutableRawPointer?) -> gboolean = { _, uri, data in
            guard let data, let uri else { return 0 }
            let handled = Unmanaged<LinkBox>.fromOpaque(data).takeUnretainedValue()
                .call(String(cString: uri))
            return handled ? 1 : 0
        }
        vv_connect(UnsafeMutableRawPointer(label), "activate-link",
                   unsafeBitCast(trampoline, to: GCallback.self), box, releaseLinkBox)
    }

    /// Connects a `GtkTextView`'s "preedit-changed": the text an input method is composing,
    /// empty once it has been committed or dropped. Its own trampoline, for the arity.
    static func onPreeditChanged(_ view: Widget, _ handler: @escaping (String) -> Void) {
        let box = Unmanaged.passRetained(TextBox(handler)).toOpaque()
        let trampoline: @convention(c) (UnsafeMutableRawPointer?, UnsafePointer<CChar>?,
                                        UnsafeMutableRawPointer?) -> Void = { _, text, data in
            guard let data else { return }
            Unmanaged<TextBox>.fromOpaque(data).takeUnretainedValue()
                .call(text.map { String(cString: $0) } ?? "")
        }
        vv_connect(UnsafeMutableRawPointer(view), "preedit-changed",
                   unsafeBitCast(trampoline, to: GCallback.self), box, releaseTextBox)
    }

    // MARK: Drops and pastes

    /// What a drop or a paste turned out to be carrying.
    ///
    /// Paths rather than bytes for files: reading them is `AttachmentIntake`'s job on
    /// both platforms, and it refuses an oversized file from its directory entry rather
    /// than after loading it.
    enum Dropped: Equatable {
        case files([String])
        case image(Data)
    }

    /// Makes `widget` accept a drop of files or an image.
    ///
    /// The handler returns whether the drop was taken; a false lets GTK fall back to
    /// whatever the widget did before — a text drag onto the composer still inserts
    /// text, because a drag carrying only text never reaches here at all.
    static func onDrop(_ widget: Widget, _ handler: @escaping (Dropped) -> Bool) {
        // A nil here is a failed `g_object_new`, and losing drag-and-drop is not worth
        // taking the window down for: the composer still accepts a paste and a typed
        // question.
        guard let controller = vv_drop_target_new() else { return }
        gtk_event_controller_set_propagation_phase(controller, GTK_PHASE_CAPTURE)
        let box = Unmanaged.passRetained(DropBox(handler)).toOpaque()
        let trampoline: @convention(c) (UnsafeMutableRawPointer?, UnsafePointer<GValue>?,
                                        Double, Double,
                                        UnsafeMutableRawPointer?) -> gboolean = { _, value, _, _, data in
            guard let data, let value, let dropped = GTK.dropped(from: value) else { return 0 }
            let taken = Unmanaged<DropBox>.fromOpaque(data).takeUnretainedValue().call(dropped)
            return taken ? 1 : 0
        }
        vv_connect(UnsafeMutableRawPointer(controller), "drop",
                   unsafeBitCast(trampoline, to: GCallback.self), box, releaseDropBox)
        gtk_widget_add_controller(widget, controller)
    }

    /// Puts text on the clipboard for other apps, the write side of `readClipboard`.
    /// `gdk_clipboard_set_text` stores the value synchronously and makes this window
    /// the clipboard owner, which is exactly what `/copy` wants: no callback, and
    /// nothing to wait on.
    static func setClipboardText(_ widget: Widget, _ text: String) {
        guard let clipboard = vv_widget_clipboard(widget) else { return }
        gdk_clipboard_set_text(clipboard, text)
    }

    static func clipboardHasFiles(_ widget: Widget) -> Bool {
        guard let clipboard = vv_widget_clipboard(widget) else { return false }
        return vv_clipboard_has_files(clipboard) != 0
    }

    static func clipboardHasText(_ widget: Widget) -> Bool {
        guard let clipboard = vv_widget_clipboard(widget) else { return false }
        return vv_clipboard_has_text(clipboard) != 0
    }

    static func clipboardHasTexture(_ widget: Widget) -> Bool {
        guard let clipboard = vv_widget_clipboard(widget) else { return false }
        return vv_clipboard_has_texture(clipboard) != 0
    }

    /// Reads the clipboard for something to attach, and calls back on the main loop.
    ///
    /// Files win, then words, then pictures — the order the pasteboard uses, decided
    /// here for the same reasons.
    ///
    /// Text is answered by returning false *without calling the handler*: the caller
    /// reads that as "not mine" and either lets GTK paste the words itself or sends
    /// them down the explicit redacting text read below. A clipboard
    /// carrying a web page's words *and* its picture is a copy of the words.
    ///
    /// But not when it is carrying a file. A file manager offers the copied file as
    /// `text/uri-list` *and* as text — GDK will serialise a file list into a string for
    /// anyone who asks for one, which is what `has_text` asks — so a text-first guard
    /// answers yes for the commonest way there is to paste a file, and the paste drops
    /// `file:///home/…` into the question instead of attaching anything. Nothing about
    /// the words-over-picture rule argues for words over a file, and the macOS side has
    /// always read it the other way round.
    ///
    /// Otherwise exactly one asynchronous read is started, because the formats on the
    /// clipboard are known up front and trying all three in turn would mean two
    /// failures per paste.
    static func readClipboard(_ widget: Widget, _ handler: @escaping (Dropped?) -> Void) -> Bool {
        guard let clipboard = vv_widget_clipboard(widget) else { return false }

        let wantsFiles = vv_clipboard_has_files(clipboard) != 0
        guard wantsFiles || vv_clipboard_has_text(clipboard) == 0 else { return false }
        guard wantsFiles || vv_clipboard_has_texture(clipboard) != 0 else { return false }
        // A read has to ask for the type the clipboard advertises. Most apps put a file
        // *list* on it even for one file, but an app that put a single `G_TYPE_FILE`
        // there answers "type not contained" to a request for a list — and the paste
        // would fail for a file that is plainly on the clipboard.
        let wantsList = vv_clipboard_has_file_list(clipboard) != 0

        // The contract this release depends on: each `vv_clipboard_read_*` below is a
        // one-line wrapper around `gdk_clipboard_read_value_async`, which GLib
        // guarantees calls its callback exactly once — on failure included. A shim that
        // grew an early return without calling back would leak this box and everything
        // the handler captured; one that called back twice would over-release it. Both
        // are fixed in the shim, never with a defensive release here.
        let box = Unmanaged.passRetained(ClipboardBox(handler)).toOpaque()
        let callback: GAsyncReadyCallback = { source, result, data in
            guard let data else { return }
            // Retained once and released here: a read answers exactly once, and the
            // closure has nothing to be kept alive for afterwards.
            let handler = Unmanaged<ClipboardBox>.fromOpaque(data).takeRetainedValue().call
            guard let source, let result, let value = vv_clipboard_read_finish(source, result)
            else { return handler(nil) }
            handler(GTK.dropped(from: value))
        }
        switch (wantsFiles, wantsList) {
        case (true, true): vv_clipboard_read_files(clipboard, callback, box)
        case (true, false): vv_clipboard_read_file(clipboard, callback, box)
        // Spelled out rather than `default`, and `(false, true)` is unreachable — but
        // by the shim, not by anything here: `vv_clipboard_has_files` is
        // `can_provide(GDK_TYPE_FILE_LIST) || can_provide(G_TYPE_FILE)` (shim.h:235), so
        // a clipboard holding a list always answers yes to both. Naming the pair that
        // way keeps the compiler honest if the tuple grows, and says where to look if
        // the two shim predicates ever stop nesting — the fix would be there, as it is
        // for the callback contract above, rather than a defensive branch here.
        case (false, _): vv_clipboard_read_texture(clipboard, callback, box)
        }
        return true
    }

    /// Reads plain text from the clipboard, and calls back on the main loop.
    ///
    /// This is separate from `readClipboard` because that function deliberately leaves
    /// text to the text view. Paste redaction cannot work after the fact — the words
    /// have to be scanned before they enter the composer — so a clipboard whose winning
    /// flavour is text is read explicitly when the caller has decided to intercept it.
    /// Once claimed, a missing clipboard is an explicit failure. Never invoke
    /// the native text paste after starting a redacted paste.
    static func readClipboardText(_ widget: Widget, _ handler: @escaping (String?) -> Void) {
        guard let clipboard = vv_widget_clipboard(widget) else { return handler(nil) }

        // The same once-only asynchronous contract as `readClipboard`: the box is
        // retained exactly until GLib's guaranteed single callback consumes it.
        let box = Unmanaged.passRetained(ClipboardTextBox(handler)).toOpaque()
        let callback: GAsyncReadyCallback = { source, result, data in
            guard let data else { return }
            let handler = Unmanaged<ClipboardTextBox>.fromOpaque(data).takeRetainedValue().call
            guard let source, let result, let raw = vv_clipboard_read_text_finish(source, result)
            else { return handler(nil) }
            defer { g_free(raw) }
            handler(String(cString: raw))
        }
        vv_clipboard_read_text(clipboard, callback, box)
    }

    /// Turns a dropped or pasted `GValue` into paths or PNG bytes.
    ///
    /// The `GValue` is borrowed in both cases and must not be unset here: a signal
    /// argument belongs to the emitter, and `gdk_clipboard_read_value_finish` is
    /// documented `transfer none` — "the returned data is owned by the instance". A
    /// `g_value_unset` on either would be a free of something still in use.
    private static func dropped(from value: UnsafePointer<GValue>) -> Dropped? {
        if vv_value_is_texture(value) != 0 {
            guard let bytes = vv_texture_png(value) else { return nil }
            // Transfer full, unlike the `GValue` this came out of: `vv_texture_png` ends
            // at `gdk_texture_save_to_png_bytes`, which encodes into a fresh `GBytes`
            // rather than lending one the texture owns. So this release is a release and
            // not the double free the paragraph above is about.
            defer { g_bytes_unref(bytes) }
            // `gsize`, not `Int`: it is unsigned and platform-width, and a mismatch
            // here is a pointer type error rather than a conversion.
            var size: gsize = 0
            guard let raw = g_bytes_get_data(bytes, &size), size > 0 else { return nil }
            return .image(Data(bytes: raw, count: Int(size)))
        }
        guard let array = vv_value_file_paths(value) else { return nil }
        // Transfer full, and the one place this file frees memory it did not allocate:
        // `vv_value_file_paths` builds a fresh NUL-terminated `strv` of copied paths
        // rather than handing back anything owned by the `GValue`. A shim that ever
        // "simplified" that into a borrowed pointer would turn this into a double free —
        // which is why the shim says so at its own end too.
        defer { g_strfreev(array) }
        var paths: [String] = []
        var cursor = array
        while let entry = cursor.pointee {
            paths.append(String(cString: entry))
            cursor += 1
        }
        return paths.isEmpty ? nil : .files(paths)
    }

    private final class DropBox {
        let call: (Dropped) -> Bool
        init(_ call: @escaping (Dropped) -> Bool) { self.call = call }
    }
    private static let releaseDropBox: GClosureNotify = { data, _ in
        guard let data else { return }
        Unmanaged<DropBox>.fromOpaque(data).release()
    }

    private final class ClipboardBox {
        let call: (Dropped?) -> Void
        init(_ call: @escaping (Dropped?) -> Void) { self.call = call }
    }

    private final class AlertBox {
        let dialog: UnsafeMutableRawPointer
        let call: (Bool) -> Void

        init(dialog: UnsafeMutableRawPointer, _ call: @escaping (Bool) -> Void) {
            self.dialog = dialog
            self.call = call
        }

        deinit { g_object_unref(dialog) }
    }

    private final class KeyBox {
        let call: (UInt32, UInt32) -> Bool
        init(_ call: @escaping (UInt32, UInt32) -> Bool) { self.call = call }
    }
    private static let releaseKeyBox: GClosureNotify = { data, _ in
        guard let data else { return }
        Unmanaged<KeyBox>.fromOpaque(data).release()
    }

    private final class TextBox {
        let call: (String) -> Void
        init(_ call: @escaping (String) -> Void) { self.call = call }
    }
    private static let releaseTextBox: GClosureNotify = { data, _ in
        guard let data else { return }
        Unmanaged<TextBox>.fromOpaque(data).release()
    }

    private final class PasteBox {
        let call: () -> Bool
        init(_ call: @escaping () -> Bool) { self.call = call }
    }
    private static let releasePasteBox: GClosureNotify = { data, _ in
        guard let data else { return }
        Unmanaged<PasteBox>.fromOpaque(data).release()
    }

    private final class ClipboardTextBox {
        let call: (String?) -> Void
        init(_ call: @escaping (String?) -> Void) { self.call = call }
    }

    private final class LinkBox {
        let call: (String) -> Bool
        init(_ call: @escaping (String) -> Bool) { self.call = call }
    }
    private static let releaseLinkBox: GClosureNotify = { data, _ in
        guard let data else { return }
        Unmanaged<LinkBox>.fromOpaque(data).release()
    }

    // MARK: Threading

    /// Runs `work` on the GTK main loop.
    ///
    /// This is the **only** correct way to touch the interface from a Swift concurrency
    /// task on Linux. A GLib main loop does not drain libdispatch's main queue, so
    /// `DispatchQueue.main.async` never fires and a `MainActor` hop hangs forever — and
    /// it fails silently, with no warning and no crash, so the symptom is a window that
    /// simply never updates.
    static func onMainLoop(_ work: @escaping () -> Void) {
        let box = Unmanaged.passRetained(Box(work)).toOpaque()
        let trampoline: @convention(c) (UnsafeMutableRawPointer?) -> gboolean = { data in
            guard let data else { return 0 }
            let unmanaged = Unmanaged<Box>.fromOpaque(data)
            unmanaged.takeUnretainedValue().call()
            unmanaged.release()
            return 0   // G_SOURCE_REMOVE
        }
        g_idle_add(unsafeBitCast(trampoline, to: GSourceFunc.self), box)
    }

    /// Runs `work` on the GTK main loop after `interval` seconds.
    ///
    /// The delayed counterpart to `onMainLoop` — the `SnapshotCoalescer`'s flush timer
    /// is scheduled through here so it fires on the same GLib thread every other
    /// session callback does. `DispatchQueue.main.asyncAfter` would schedule onto a
    /// queue nothing drains; see `onMainLoop` for why that fails silently.
    static func after(_ interval: TimeInterval, _ work: @escaping () -> Void) {
        let box = Unmanaged.passRetained(Box(work)).toOpaque()
        let trampoline: @convention(c) (UnsafeMutableRawPointer?) -> gboolean = { data in
            guard let data else { return 0 }
            Unmanaged<Box>.fromOpaque(data).takeUnretainedValue().call()
            return 0   // G_SOURCE_REMOVE — the destroy notify releases the box
        }
        let release: @convention(c) (UnsafeMutableRawPointer?) -> Void = { data in
            guard let data else { return }
            Unmanaged<Box>.fromOpaque(data).release()
        }
        // `_full` rather than `g_timeout_add` for the destroy notify: GLib runs it
        // exactly once — after the one-shot fires, or when the source is removed
        // without firing — so the box cannot leak on a main loop torn down early.
        g_timeout_add_full(0, guint(interval * 1000),
                           unsafeBitCast(trampoline, to: GSourceFunc.self), box,
                           unsafeBitCast(release, to: GDestroyNotify.self))
    }

    /// Asks before a destructive action, answering true only for its destructive button.
    ///
    /// Cancel is both the Escape answer and the Return default: the destructive half of
    /// an irreversible action should never be the button a keyboard confirms by habit.
    /// The callback runs on the main loop because the operation is begun there; GLib's
    /// async contract calls it exactly once, which is also what balances the retained
    /// closure below.
    static func confirmDestructiveAction(parent: Widget,
                                         message: String,
                                         detail: String,
                                         confirmLabel: String,
                                         handler: @escaping (Bool) -> Void) {
        guard let dialog = vv_alert_dialog_new(message, detail, "Cancel", confirmLabel)
        else { return }
        let box = Unmanaged.passRetained(AlertBox(dialog: dialog, handler)).toOpaque()
        let callback: GAsyncReadyCallback = { _, result, data in
            guard let data else { return }
            // Retained once and released here. The alert object itself is owned by the
            // box for the same span: `choose` is asynchronous, and lending it the only
            // reference would let the dialog vanish before its answer arrived.
            let alert = Unmanaged<AlertBox>.fromOpaque(data).takeRetainedValue()
            guard let result else { return alert.call(false) }
            alert.call(vv_alert_dialog_choice(alert.dialog, result) == 1)
        }
        vv_alert_dialog_choose(dialog, vv_window(parent), callback, box)
    }

    // MARK: Layout

    /// Keep borrowed widget pointers valid when the window manager closes the panel.
    static func hideOnClose(_ window: Widget) {
        gtk_window_set_hide_on_close(vv_window(window), 1)
    }

    static func verticalBox(spacing: Int32 = 0) -> Widget { vv_vbox(spacing) }
    static func horizontalBox(spacing: Int32 = 0) -> Widget { vv_hbox(spacing) }

    static func append(_ parent: Widget, _ child: Widget) {
        gtk_box_append(vv_box(parent), child)
    }

    static func prepend(_ parent: Widget, _ child: Widget) {
        gtk_box_prepend(vv_box(parent), child)
    }

    static func removeAllChildren(of parent: Widget) {
        while let child = gtk_widget_get_first_child(parent) {
            gtk_box_remove(vv_box(parent), child)
        }
    }

    static func removeChild(of parent: Widget, _ child: Widget) {
        gtk_box_remove(vv_box(parent), child)
    }

    static func margins(_ widget: Widget, _ all: Int32) { vv_set_margins(widget, all) }

    static func addStyle(_ widget: Widget, _ name: String) {
        gtk_widget_add_css_class(widget, name)
    }

    /// A thin vertical rule, for separating groups inside a horizontal box.
    static func verticalSeparator() -> Widget {
        gtk_separator_new(GTK_ORIENTATION_VERTICAL)
    }

    // MARK: Text

    /// A wrapping, selectable label carrying Pango markup.
    ///
    /// Markup rather than a text view: it gives bold, italic, monospace, colour and
    /// clickable links for the cost of one string, with no tag table to manage — which
    /// is most of what rendering a research answer needs.
    static func markupLabel(_ markup: String) -> Widget {
        let label = gtk_label_new(nil)!
        gtk_label_set_markup(vv_label(label), markup)
        gtk_label_set_wrap(vv_label(label), 1)
        gtk_label_set_wrap_mode(vv_label(label), PANGO_WRAP_WORD_CHAR)
        gtk_label_set_xalign(vv_label(label), 0)
        gtk_label_set_selectable(vv_label(label), 1)
        gtk_widget_set_halign(label, GTK_ALIGN_FILL)
        return label
    }

    /// A label that belongs to the window rather than to an answer: not selectable, which
    /// also keeps it out of the Tab order. GTK focuses the first widget that takes focus
    /// when a window opens and selects its text, so a selectable title opened highlighted.
    static func interfaceLabel(_ markup: String) -> Widget {
        let label = markupLabel(markup)
        gtk_label_set_selectable(vv_label(label), 0)
        return label
    }

    static func setMarkup(_ label: Widget, _ markup: String) {
        gtk_label_set_markup(vv_label(label), markup)
    }

    /// Scrolls by whole pages, less a little so a line stays in view to read on from.
    static func scroll(_ scroller: Widget, byPages pages: Double) {
        guard let adjustment = gtk_scrolled_window_get_vadjustment(vv_scrolled(scroller)) else { return }
        gtk_adjustment_set_value(adjustment, gtk_adjustment_get_value(adjustment)
                                 + pages * gtk_adjustment_get_page_increment(adjustment))
    }

    /// A scroller that grows with its content up to `maxHeight`, then scrolls.
    ///
    /// `propagate-natural-height` plus `max-content-height` is the whole supported
    /// recipe; a manual size-allocate handler is the usual wrong answer.
    static func scrolled(_ child: Widget, maxHeight: Int32? = nil) -> Widget {
        let scroller = gtk_scrolled_window_new()!
        gtk_scrolled_window_set_child(vv_scrolled(scroller), child)
        gtk_scrolled_window_set_policy(vv_scrolled(scroller), GTK_POLICY_NEVER, GTK_POLICY_AUTOMATIC)
        if let maxHeight {
            gtk_scrolled_window_set_propagate_natural_height(vv_scrolled(scroller), 1)
            gtk_scrolled_window_set_max_content_height(vv_scrolled(scroller), maxHeight)
        } else {
            gtk_widget_set_vexpand(scroller, 1)
        }
        return scroller
    }

    /// Whether the scroller is at (or within a few pixels of) the end of its content.
    static func isScrolledToBottom(_ scroller: Widget) -> Bool {
        guard let adjustment = gtk_scrolled_window_get_vadjustment(vv_scrolled(scroller)) else { return true }
        return isAtEnd(adjustment)
    }

    /// Scrolls to the end of the content as last laid out. Content changed since then
    /// has no height yet, which is why `ScrollFollower` does this after the layout.
    static func scrollToBottom(_ scroller: Widget) {
        guard let adjustment = gtk_scrolled_window_get_vadjustment(vv_scrolled(scroller)) else { return }
        moveToEnd(adjustment)
    }

    /// How far down `container` a child of it starts, as last laid out.
    static func top(of child: Widget, in container: Widget) -> Double {
        var bounds = graphene_rect_t()
        guard gtk_widget_compute_bounds(child, container, &bounds) != 0 else { return 0 }
        return Double(bounds.origin.y)
    }

    static func isAtEnd(_ adjustment: UnsafeMutablePointer<GtkAdjustment>) -> Bool {
        let end = gtk_adjustment_get_upper(adjustment) - gtk_adjustment_get_page_size(adjustment)
        return gtk_adjustment_get_value(adjustment) >= end - 8
    }

    static func moveToEnd(_ adjustment: UnsafeMutablePointer<GtkAdjustment>) {
        gtk_adjustment_set_value(adjustment,
                                 gtk_adjustment_get_upper(adjustment) - gtk_adjustment_get_page_size(adjustment))
    }

    /// The composer: a wrapping text view.
    static func textView() -> Widget {
        let view = gtk_text_view_new()!
        // Tab moves on to the next control. Typing a tab character instead left the keyboard
        // no way out of the composer, which is where every session starts.
        gtk_text_view_set_accepts_tab(vv_text_view(view), 0)
        gtk_text_view_set_wrap_mode(vv_text_view(view), GTK_WRAP_WORD_CHAR)
        gtk_text_view_set_top_margin(vv_text_view(view), 6)
        gtk_text_view_set_bottom_margin(vv_text_view(view), 6)
        gtk_text_view_set_left_margin(vv_text_view(view), 8)
        gtk_text_view_set_right_margin(vv_text_view(view), 8)
        return view
    }

    static func text(of view: Widget) -> String {
        let buffer = gtk_text_view_get_buffer(vv_text_view(view))
        var start = GtkTextIter()
        var end = GtkTextIter()
        gtk_text_buffer_get_bounds(buffer, &start, &end)
        guard let raw = gtk_text_buffer_get_text(buffer, &start, &end, 0) else { return "" }
        defer { g_free(raw) }
        return String(cString: raw)
    }

    /// Calls back after every change to a text view's text, typed or set.
    static func onTextChanged(_ view: Widget, _ handler: @escaping () -> Void) {
        guard let buffer = gtk_text_view_get_buffer(vv_text_view(view)) else { return }
        onSignal(UnsafeMutableRawPointer(buffer), "changed", handler)
    }

    static func setText(_ view: Widget, _ value: String) {
        gtk_text_buffer_set_text(gtk_text_view_get_buffer(vv_text_view(view)), value, -1)
    }

    /// The composer state a delayed paste is allowed to land in.
    ///
    /// GTK's clipboard answer is asynchronous, so the text and selection at callback
    /// time may no longer be the ones the paste was aimed at. The whole text is part of
    /// the snapshot because the buffer exposes no revision counter; a same-length edit
    /// is still an edit, and a paste may not delete or displace it.
    struct ComposerSnapshot: Equatable {
        let text: String
        let insertionOffset: Int
        let selectionStart: Int?
        let selectionEnd: Int?
    }

    static func composerSnapshot(_ view: Widget) -> ComposerSnapshot {
        let buffer = gtk_text_view_get_buffer(vv_text_view(view))
        var insertion = GtkTextIter()
        if let mark = gtk_text_buffer_get_insert(buffer) {
            gtk_text_buffer_get_iter_at_mark(buffer, &insertion, mark)
        }
        var start = GtkTextIter()
        var end = GtkTextIter()
        let hasSelection = gtk_text_buffer_get_selection_bounds(buffer, &start, &end) != 0
        return ComposerSnapshot(
            text: text(of: view),
            insertionOffset: Int(gtk_text_iter_get_offset(&insertion)),
            selectionStart: hasSelection ? Int(gtk_text_iter_get_offset(&start)) : nil,
            selectionEnd: hasSelection ? Int(gtk_text_iter_get_offset(&end)) : nil)
    }

    /// Inserts only if the composer is exactly as it was when the paste began.
    ///
    /// Restoring an old selection instead would be worse: typing that happened while the
    /// clipboard answered is the user's newest edit, and moving the caret back across it
    /// can still delete or displace work. A stale paste is refused; the clipboard is
    /// intact and the reader can paste again deliberately.
    static func insertTextIfUnchanged(_ view: Widget, _ value: String,
                                      expected: ComposerSnapshot) -> Bool {
        guard composerSnapshot(view) == expected else { return false }
        insertText(view, value)
        return true
    }

    /// Inserts text as a paste would: replacing any selection, at the caret, with the
    /// caret left after it and scrolled into view.
    ///
    /// Needed only because a redacted paste cannot be handed back to GTK — the text
    /// view has no hook that lets the words be changed on the way in. It is kept as
    /// close to the widget's own paste as GTK exposes, rather than becoming a second
    /// editing implementation.
    static func insertText(_ view: Widget, _ value: String) {
        let textView = vv_text_view(view)
        let buffer = gtk_text_view_get_buffer(textView)
        let editable = gtk_text_view_get_editable(textView)
        // One user action: replacing a selection is otherwise half a paste to undo.
        gtk_text_buffer_begin_user_action(buffer)
        gtk_text_buffer_delete_selection(buffer, 1, editable)
        gtk_text_buffer_insert_interactive_at_cursor(buffer, value, -1, editable)
        gtk_text_buffer_end_user_action(buffer)
        if let insertion = gtk_text_buffer_get_insert(buffer) {
            gtk_text_view_scroll_mark_onscreen(textView, insertion)
        }
    }

    /// A search field. GTK waits for a pause in the typing before "search-changed".
    static func searchEntry(_ placeholder: String) -> Widget {
        let entry = gtk_search_entry_new()!
        vv_search_entry_set_placeholder(entry, placeholder)
        setAccessibleLabel(placeholder, on: entry)
        return entry
    }

    static func entryText(_ entry: Widget) -> String {
        vv_entry_text(entry).map { String(cString: $0) } ?? ""
    }

    static func setEntryText(_ entry: Widget, _ text: String) {
        vv_entry_set_text(entry, text)
    }

    static func button(_ title: String, _ action: @escaping () -> Void) -> Widget {
        let button = gtk_button_new_with_label(title)!
        // A click leaves the focus in the composer, so the next thing typed lands there.
        // Tab still reaches every button.
        gtk_widget_set_focus_on_click(button, 0)
        onSignal(UnsafeMutableRawPointer(button), "clicked", action)
        return button
    }

    /// A button whose face is a widget rather than a string — the history rows are one
    /// big click target with two lines in them, which a string label cannot be.
    static func button(content: Widget, _ action: @escaping () -> Void) -> Widget {
        let button = gtk_button_new()!
        gtk_button_set_child(vv_button(button), content)
        gtk_widget_set_focus_on_click(button, 0)
        onSignal(UnsafeMutableRawPointer(button), "clicked", action)
        return button
    }

    /// One of several buttons of which exactly one is pressed. `action` runs for the one
    /// that becomes pressed, whether by a click or through `choose`.
    static func choice(_ title: String, in group: Widget?, _ action: @escaping () -> Void) -> Widget {
        let button = gtk_toggle_button_new_with_label(title)!
        if let group { gtk_toggle_button_set_group(vv_toggle(button), vv_toggle(group)) }
        onSignal(UnsafeMutableRawPointer(button), "toggled") {
            if gtk_toggle_button_get_active(vv_toggle(button)) != 0 { action() }
        }
        return button
    }

    static func choose(_ choice: Widget) {
        gtk_toggle_button_set_active(vv_toggle(choice), 1)
    }

    static func icon(_ name: String) -> Widget {
        gtk_image_new_from_icon_name(name)!
    }

    static func iconButton(_ icon: String, label: String, tooltip: String? = nil,
                           _ action: @escaping () -> Void) -> Widget {
        let button = gtk_button_new_from_icon_name(icon)!
        // Centred in a tall row rather than stretched to it: a remove button
        // beside a two-line label is an icon at the row's side, not a frame
        // around the row.
        gtk_widget_set_valign(button, GTK_ALIGN_CENTER)
        setAccessibleLabel(label, on: button)
        gtk_widget_set_tooltip_text(button, tooltip ?? label)
        onSignal(UnsafeMutableRawPointer(button), "clicked", action)
        return button
    }

    static func flowBox(spacing: UInt32) -> Widget {
        let flow = gtk_flow_box_new()!
        gtk_flow_box_set_selection_mode(vv_flow_box(flow), GTK_SELECTION_NONE)
        gtk_flow_box_set_column_spacing(vv_flow_box(flow), spacing)
        gtk_flow_box_set_row_spacing(vv_flow_box(flow), spacing)
        return flow
    }

    static func appendFlow(_ flow: Widget, _ child: Widget) {
        gtk_flow_box_append(vv_flow_box(flow), child)
    }

    static func setAccessibleDescription(_ description: String, on widget: Widget) {
        vv_accessible_set_description(widget, description)
    }

    static func scrollToRow(_ index: Int,
                            count: Int,
                            spacing: Int32,
                            in scroller: Widget) {
        guard count > 0, (0..<count).contains(index),
              let adjustment = gtk_scrolled_window_get_vadjustment(vv_scrolled(scroller))
        else { return }
        let lower = gtk_adjustment_get_lower(adjustment)
        let upper = gtk_adjustment_get_upper(adjustment)
        let page = gtk_adjustment_get_page_size(adjustment)
        let maximum = max(lower, upper - page)
        let totalSpacing = Double(spacing) * Double(max(0, count - 1))
        let contentHeight = max(0, upper - lower)
        let averageRow = contentHeight > totalSpacing
            ? (contentHeight - totalSpacing) / Double(count) : 0
        guard averageRow > 0 else { return }
        let center = Double(index) * (averageRow + Double(spacing)) + averageRow / 2
        let desired = center - page / 2
        gtk_adjustment_set_value(adjustment, min(maximum, max(lower, desired)))
    }

    static func setTextAndPlaceCursorAtEnd(_ view: Widget, _ value: String) {
        guard let buffer = gtk_text_view_get_buffer(vv_text_view(view)) else { return }
        gtk_text_buffer_set_text(buffer, value, -1)
        var end = GtkTextIter()
        gtk_text_buffer_get_end_iter(buffer, &end)
        gtk_text_buffer_place_cursor(buffer, &end)
        gtk_widget_grab_focus(view)
    }

    static func setAccessibleLabel(_ label: String, on widget: Widget) {
        vv_accessible_set_label(widget, label)
    }

    /// Attaches a key controller in the default bubble phase.
    static func observeKeys(_ widget: Widget,
                            _ handler: @escaping (UInt32, UInt32) -> Bool) {
        let controller = gtk_event_controller_key_new()!
        onKeyPressed(UnsafeMutableRawPointer(controller), handler)
        gtk_widget_add_controller(widget, controller)
    }

    // MARK: Keys

    /// Numpad and ISO Enter as well as the main one — otherwise a numpad Enter inserts
    /// a newline instead of sending, which reads as the app ignoring the key.
    static func isReturn(_ keyval: UInt32) -> Bool {
        keyval == vv_key_return() || keyval == vv_key_kp_enter() || keyval == vv_key_iso_enter()
    }

    static func isEscape(_ keyval: UInt32) -> Bool { keyval == vv_key_escape() }
    static func isTab(_ keyval: UInt32) -> Bool { keyval == UInt32(GDK_KEY_Tab) }
    /// True for up, false for down, nil for any other key.
    static func verticalArrow(_ keyval: UInt32) -> Bool? {
        switch Int32(bitPattern: keyval) {
        case GDK_KEY_Up, GDK_KEY_KP_Up: return true
        case GDK_KEY_Down, GDK_KEY_KP_Down: return false
        default: return nil
        }
    }
    static func hasShift(_ modifiers: UInt32) -> Bool { modifiers & vv_mask_shift() != 0 }
    static func hasControl(_ modifiers: UInt32) -> Bool { modifiers & vv_mask_control() != 0 }
    /// Alt-Return, the mirror of macOS's Option-Return: another always-a-newline key.
    static func hasAlt(_ modifiers: UInt32) -> Bool { modifiers & vv_mask_alt() != 0 }

    // MARK: Styling

    /// Whether the resolved GTK style is dark, so semantic markup can select its
    /// light-safe or dark-safe palette instead of guessing from one fixed hex.
    private static func onNotify(_ instance: UnsafeMutableRawPointer, _ property: String,
                                 _ handler: @escaping () -> Void) {
        let box = Unmanaged.passRetained(Box(handler)).toOpaque()
        let trampoline: @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?,
                                        UnsafeMutableRawPointer?) -> Void = { _, _, data in
            guard let data else { return }
            Unmanaged<Box>.fromOpaque(data).takeUnretainedValue().call()
        }
        vv_connect(instance, "notify::\(property)",
                   unsafeBitCast(trampoline, to: GCallback.self), box, releaseBox)
    }

    static func prefersDarkAppearance(_ widget: Widget) -> Bool {
        vv_widget_prefers_dark(widget) != 0
    }

    /// Re-renders when the desktop changes dark appearance or the GTK theme while the
    /// window is open. The resolved widget color is checked again by the caller.
    static func observeAppearanceChange(_ handler: @escaping () -> Void) {
        guard let settings = gtk_settings_get_default() else { return }
        let object = UnsafeMutableRawPointer(settings)
        onNotify(object, "gtk-theme-name", handler)
        onNotify(object, "gtk-application-prefer-dark-theme", handler)
    }

    static func applyStylesheet(_ css: String) {
        guard let display = gdk_display_get_default() else { return }
        let provider = gtk_css_provider_new()!
        vv_css_load(provider, css)
        vv_add_style_provider(display, provider)
        // `GtkCssProvider` is a final type with no public struct, so Swift imports it as
        // `OpaquePointer` — and there is no implicit conversion from that to the
        // `gpointer` that `g_object_unref` takes, unlike from a typed pointer. The cast
        // has to be spelled.
        g_object_unref(UnsafeMutableRawPointer(provider))
    }

    // MARK: Escaping

    /// Escapes text for inclusion in Pango markup.
    ///
    /// Mandatory for anything from the model or the web: one unescaped `<` in a search
    /// result's title makes `gtk_label_set_markup` reject the string, and the whole
    /// paragraph renders as an error message.
    static func escape(_ text: String) -> String {
        guard let escaped = g_markup_escape_text(text, -1) else { return "" }
        defer { g_free(escaped) }
        return String(cString: escaped)
    }

    /// Opens a URI in the user's browser, but only if it is one Vervellum fetched.
    ///
    /// The scheme check is the point: GTK's default `activate-link` handler will launch
    /// *any* URI in a label, including `file://`. Since the markup is built from model
    /// output, the handler is taken over and restricted to http(s).
    @discardableResult
    static func openLink(_ uri: String) -> Bool {
        // The shared predicate, so the GTK reader and the macOS panel open the same set
        // of addresses. See `SourceHarvester.openableURL`.
        guard let url = SourceHarvester.openableURL(uri) else { return false }
        g_app_info_launch_default_for_uri(url.absoluteString, nil, nil)
        return true
    }
}
#endif
