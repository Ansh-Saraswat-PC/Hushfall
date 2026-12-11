import AppKit

/// The little surprise card that appears when you open one of Santa's presents.
@MainActor
final class GiftPopup {
    private var panel: NSPanel?
    private var hideWork: DispatchWorkItem?
    private var lastIndex = -1

    static let surprises: [(String, String)] = [
        ("☕️", "Hot cocoa, extra marshmallows. Take five — you've earned it."),
        ("🧦", "Fuzzy socks! Your toes say thank you."),
        ("🍪", "Gingerbread, still warm from the oven."),
        ("🧣", "A hand-knitted scarf in your favourite colour."),
        ("📚", "A quiet evening and a good book are waiting for you."),
        ("🕯️", "A candle that smells of pine needles and fresh snow."),
        ("✨", "A little sparkle for a long day. You're doing great."),
        ("🎶", "Put on your favourite song. Nobody's watching."),
        ("⛄️", "Hold ⌥ Option and roll a snowball through a drift. Stack three!"),
        ("🌟", "Make a wish. The first star tonight is yours."),
        ("🦌", "Rudolph says hi. He saw you working hard."),
        ("🎁", "The best present: a stretch, a glass of water, and a deep breath."),
    ]

    func show(near point: NSPoint) {
        var i = Int.random(in: 0..<GiftPopup.surprises.count)
        if i == lastIndex { i = (i + 1) % GiftPopup.surprises.count }
        lastIndex = i
        let (emoji, text) = GiftPopup.surprises[i]

        panel?.orderOut(nil)
        let size = NSSize(width: 280, height: 92)
        let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main
        var origin = NSPoint(x: point.x - size.width / 2, y: point.y + 24)
        if let vf = screen?.visibleFrame {
            origin.x = min(max(origin.x, vf.minX + 8), vf.maxX - size.width - 8)
            origin.y = min(max(origin.y, vf.minY + 8), vf.maxY - size.height - 8)
        }

        let p = NSPanel(contentRect: NSRect(origin: origin, size: size),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let card = ClickToClose(frame: NSRect(origin: .zero, size: size))
        card.material = .popover
        card.state = .active
        card.wantsLayer = true
        card.layer?.cornerRadius = 16
        card.layer?.masksToBounds = true
        card.onClick = { [weak self] in self?.hide() }

        let icon = NSTextField(labelWithString: emoji)
        icon.font = .systemFont(ofSize: 40)
        let title = NSTextField(labelWithString: "A present from Santa!")
        title.font = .systemFont(ofSize: 13, weight: .semibold)
        let body = NSTextField(wrappingLabelWithString: text)
        body.font = .systemFont(ofSize: 12)
        body.textColor = .secondaryLabelColor
        body.preferredMaxLayoutWidth = 190

        let words = NSStackView(views: [title, body])
        words.orientation = .vertical
        words.alignment = .leading
        words.spacing = 3
        let row = NSStackView(views: [icon, words])
        row.orientation = .horizontal
        row.alignment = .centerY
        row.spacing = 12
        row.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 16),
            row.trailingAnchor.constraint(lessThanOrEqualTo: card.trailingAnchor, constant: -14),
            row.centerYAnchor.constraint(equalTo: card.centerYAnchor),
        ])
        p.contentView = card

        p.alphaValue = 0
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.25
            p.animator().alphaValue = 1
        }
        panel = p

        hideWork?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.hide() }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 6, execute: work)
    }

    func hide() {
        guard let p = panel else { return }
        panel = nil
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.3
            p.animator().alphaValue = 0
        }, completionHandler: {
            p.orderOut(nil)
        })
    }
}

/// The card closes when you click it.
private final class ClickToClose: NSVisualEffectView {
    var onClick: (() -> Void)?
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onClick?() }
}
