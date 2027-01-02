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
    var isFollowing = true {
        didSet { if isFollowing { opensAtLastTurn = false } }
    }

    /// Set by `openAtLastTurn` until the thread has been laid out.
    private var opensAtLastTurn = false

    /// Set while the scroller shows something other than the thread, whose place must
    /// neither move that content nor be changed by it.
    var isPaused = false

    init(_ scroller: GTK.Widget, turns: GTK.Widget) {
        guard let adjustment = gtk_scrolled_window_get_vadjustment(vv_scrolled(scroller)) else { return }
        GTK.onSignal(UnsafeMutableRawPointer(adjustment), "changed") { [weak self] in
            guard let self, !self.isPaused else { return }
            if self.isFollowing { GTK.moveToEnd(adjustment) }
            guard self.opensAtLastTurn else { return }
            self.opensAtLastTurn = false
            // The new extent is known, the place of each turn is not: this signal comes
            // from the middle of the layout.
            GTK.onMainLoop { [weak self] in
                guard self?.isPaused == false, let turn = gtk_widget_get_last_child(turns) else { return }
                gtk_adjustment_set_value(adjustment, GTK.top(of: turn, in: turns))
            }
        }
        GTK.onSignal(UnsafeMutableRawPointer(adjustment), "value-changed") { [weak self] in
            guard let self, !self.isPaused else { return }
            self.isFollowing = GTK.isAtEnd(adjustment)
        }
    }

    /// Shows the last question at the top, for a saved thread that is being opened. Its end
    /// is follow-up suggestions, which are no place to start reading.
    func openAtLastTurn() {
        isFollowing = false
        opensAtLastTurn = true
    }
}
#endif
