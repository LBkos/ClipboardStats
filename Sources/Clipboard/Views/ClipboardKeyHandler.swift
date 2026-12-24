import AppKit
import SwiftUI

/// A field editor consumes arrow keys before a SwiftUI key handler can see them.
/// Only inspect events delivered to the visible popover's own key window.
struct ClipboardKeyHandler: NSViewRepresentable {
    let handle: (ClipboardNavigation.Key, Bool) -> Bool

    final class Host: NSView {
        var handle: ((ClipboardNavigation.Key, Bool) -> Bool)?
        private var token: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            stop()
            guard window != nil else { return }
            token = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self, let window = self.window, window.isKeyWindow,
                      window === event.window, !self.isHiddenOrHasHiddenAncestor,
                      (window.firstResponder as? NSTextView)?.hasMarkedText() != true,
                      let key = ClipboardNavigation.Key(code: event.keyCode, modifiers: event.modifierFlags),
                      self.handle?(key, event.isARepeat) == true else { return event }
                return nil
            }
        }

        func stop() {
            if let token { NSEvent.removeMonitor(token) }
            token = nil
        }
    }

    func makeNSView(context: Context) -> Host { Host() }
    func updateNSView(_ view: Host, context: Context) { view.handle = handle }
    static func dismantleNSView(_ view: Host, coordinator: ()) { view.stop() }
}
