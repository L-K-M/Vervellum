#if os(Linux)
import CGtk

/// Keeps a scroller at the end of its content while the reader is at the end.
///
/// The obvious version, scrolling from an idle after changing the content, does not hold.
/// GTK lays the change out with its next frame, which is usually later than the idle, so
/// the scroll goes to the *old* end. The content then grows past it, the next check finds
/// the reader "scrolled up", and an answer longer than the window stops following after
/// its first screenful.
///
/// The adjustment knows when the new height is real: it emits "changed" for a new extent
/// and "value-changed" for a scroll, whoever did it.
///
/// Each handler uses the adjustment that is emitting, never the scroller: GTK also emits
/// these while it takes a scroller apart.
final class ScrollFollower {

    /// Whether growth keeps the end in view. Scrolling away clears it, scrolling back to
    /// the end sets it, and the panel sets it for a question that was just asked.
    var isFollowing = true

    /// Set while the scroller shows something other than the thread, whose place must
    /// neither move that content nor be changed by it.
    var isPaused = false

    init(_ scroller: GTK.Widget) {
        guard let adjustment = gtk_scrolled_window_get_vadjustment(vv_scrolled(scroller)) else { return }
        GTK.onSignal(UnsafeMutableRawPointer(adjustment), "changed") { [weak self] in
            guard let self, self.isFollowing, !self.isPaused else { return }
            GTK.moveToEnd(adjustment)
        }
        GTK.onSignal(UnsafeMutableRawPointer(adjustment), "value-changed") { [weak self] in
            guard let self, !self.isPaused else { return }
            self.isFollowing = GTK.isAtEnd(adjustment)
        }
    }
}
#endif
