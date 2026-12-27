import AppKit

@MainActor
func makeToolPopover() -> NSPopover {
    let popover = NSPopover()
    popover.behavior = .transient
    popover.animates = false
    popover.appearance = NSAppearance(named: .darkAqua)
    return popover
}

private final class Swatch: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Shared by the screen overlay and non-activating pin toolbar.
@MainActor
final class Palette: NSObject {
    private var popover: NSPopover?
    private weak var trigger: NSButton?
    private(set) var index: Int
    var color: NSColor { Preferences.colors[index] }
    var isShown: Bool { popover?.isShown == true }

    init(index: Int) {
        self.index = index
        super.init()
    }

    func attach(to button: NSButton) {
        trigger = button
        let sample = NSImage(size: NSSize(width: 15, height: 15), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: 4.5, yRadius: 4.5).fill()
            return true
        }
        sample.isTemplate = true
        button.image = sample
        button.contentTintColor = color
        button.setAccessibilityLabel("批注颜色，当前为" + Preferences.names[index])
    }

    var choices: [NSButton] {
        let stack = (popover?.contentViewController?.view as? NSStackView)
            ?? (popover?.contentViewController?.view.subviews.first as? NSStackView)
        return stack?.arrangedSubviews.compactMap { $0 as? NSButton } ?? []
    }

    private func makeChoices() -> NSStackView {
        let row = NSStackView()
        row.orientation = .horizontal
        row.spacing = 4
        row.edgeInsets = NSEdgeInsets(top: 8, left: 10, bottom: 8, right: 10)
        for i in Preferences.colors.indices {
            let name = Preferences.names[i]
            let symbol = i == index ? "circle.inset.filled" : "circle.fill"
            let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: name)!
            let item = Swatch(image: icon, target: self, action: #selector(choose))
            item.refusesFirstResponder = true
            item.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 19, weight: .medium)
            item.isBordered = false
            item.contentTintColor = Preferences.colors[i]
            item.tag = i
            item.toolTip = name
            item.setAccessibilityLabel(name)
            item.setAccessibilitySelected(i == index)
            item.widthAnchor.constraint(equalToConstant: 28).isActive = true
            item.heightAnchor.constraint(equalToConstant: 28).isActive = true
            row.addArrangedSubview(item)
        }
        row.frame.size = row.fittingSize
        return row
    }

    func toggle() {
        if isShown { close(); return }
        guard let trigger, let parent = trigger.window else { return }
        let row = makeChoices()
        let container = PopoverKeyView(frame: CGRect(origin: .zero, size: row.frame.size))
        container.keyTarget = parent.contentView?.acceptsFirstResponder == true ? parent.contentView : nil
        container.addSubview(row)
        let controller = NSViewController()
        controller.view = container
        let popover = popover ?? makeToolPopover()
        self.popover = popover
        popover.contentViewController = controller
        popover.contentSize = container.frame.size
        let rect = parent.convertToScreen(trigger.convert(trigger.bounds, to: nil))
        let bottom = parent.screen?.visibleFrame.minY ?? 0
        let edge: NSRectEdge = rect.minY - bottom > popover.contentSize.height + 28 ? .minY : .maxY
        popover.show(relativeTo: trigger.bounds, of: trigger, preferredEdge: edge)
        // The screenshot canvas is above normal AppKit windows.
        if let window = controller.view.window {
            if window.level.rawValue < parent.level.rawValue { window.level = parent.level }
            window.makeFirstResponder(container)
        }
    }

    func close() { popover?.close() }

    @objc private func choose(_ item: NSButton) {
        index = item.tag
        if let trigger { attach(to: trigger) }
        close()
    }
}
