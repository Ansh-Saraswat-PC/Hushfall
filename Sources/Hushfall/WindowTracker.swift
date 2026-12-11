import AppKit
import CoreGraphics
import SnowCore

/// Reads on-screen window frames with CGWindowList. Window bounds and owner
/// PIDs need no Screen Recording or Accessibility permission (only window
/// titles would), and nothing here leaves the Mac.
struct WindowTracker {

    func snapshot() -> [TrackedWindow] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }
        let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        var focusedTaken = false
        var out: [TrackedWindow] = []
        out.reserveCapacity(list.count)

        // The list is ordered front-to-back.
        for info in list {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
                  // Our own main window counts too: snow settles on it like any other.
                  // (The snow overlays and popups aren't at the normal window layer.)
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t,
                  let number = info[kCGWindowNumber as String] as? Int,
                  let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let b = CGRect(dictionaryRepresentation: boundsDict as CFDictionary)
            else { continue }

            let alpha = info[kCGWindowAlpha as String] as? Double ?? 1
            guard alpha > 0.1, b.width >= 80, b.height >= 40 else { continue }

            // The frontmost window of the active app is the "warm" one.
            let focused = !focusedTaken && pid == frontPID
            if focused { focusedTaken = true }

            out.append(TrackedWindow(
                id: number,
                rect: Rect(x: Float(b.minX), y: Float(b.minY), w: Float(b.width), h: Float(b.height)),
                focused: focused))
        }
        return out
    }
}

enum ScreenGeometry {
    /// Height of the primary display: converts Cocoa (bottom-left origin) to
    /// global top-left-origin coordinates.
    static var primaryHeight: CGFloat {
        NSScreen.screens.first?.frame.height ?? 0
    }

    static func globalRect(_ cocoa: NSRect) -> Rect {
        let h = primaryHeight
        return Rect(x: Float(cocoa.minX), y: Float(h - cocoa.maxY),
                    w: Float(cocoa.width), h: Float(cocoa.height))
    }

    static func info(for screen: NSScreen) -> ScreenInfo {
        let frame = globalRect(screen.frame)
        // The bottom of the visible frame is the top of the Dock (if it is at the bottom).
        let floorY = Float(primaryHeight - screen.visibleFrame.minY)
        // The top of the visible frame is just below the menu bar (and the notch).
        let topY = Float(primaryHeight - screen.visibleFrame.maxY)
        return ScreenInfo(frame: frame, floorY: floorY, topY: topY)
    }

    static func globalPoint(_ p: NSPoint) -> Vec2 {
        Vec2(Float(p.x), Float(primaryHeight - p.y))
    }

    static func cocoaPoint(_ p: Vec2) -> NSPoint {
        NSPoint(x: CGFloat(p.x), y: primaryHeight - CGFloat(p.y))
    }
}
