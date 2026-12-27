import AppKit

@MainActor
final class TextTool: NSObject, NSTextFieldDelegate {
    static func icon(_ name: String, title: String) -> NSImage {
        guard name == Tool.text.icon else {
            return NSImage(systemSymbolName:name, accessibilityDescription:title) ?? NSImage()
        }
        let image = NSImage(size:NSSize(width:16,height:16),flipped:false) { _ in
            let path = NSBezierPath()
            path.move(to:CGPoint(x:2,y:12))
            path.line(to:CGPoint(x:2,y:14))
            path.line(to:CGPoint(x:14,y:14))
            path.line(to:CGPoint(x:14,y:12))
            path.move(to:CGPoint(x:8,y:14))
            path.line(to:CGPoint(x:8,y:2))
            path.move(to:CGPoint(x:5,y:2))
            path.line(to:CGPoint(x:11,y:2))
            path.lineWidth = 1.65
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            NSColor.black.setStroke()
            path.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = title
        return image
    }

    private var popover: NSPopover?
    private lazy var value = NSTextField(labelWithString: "24 pt")
    private lazy var slider = NSSlider(value: 24, minValue: 10, maxValue: 96, target: nil, action: nil)
    private var field: NSTextField?
    private var commit: ((String, CGPoint, CGFloat) -> Void)?
    var isEditing: Bool { field != nil }
    var isShown: Bool { popover?.isShown == true }
    var size: CGFloat { slider.doubleValue.rounded() }

    var popoverWindow: NSWindow? { popover?.contentViewController?.view.window }

    func sizePanel(keyTarget: NSResponder? = nil) -> NSView {
        let panel = PopoverKeyView(frame: NSRect(x:0,y:0,width:248,height:56))
        panel.keyTarget = keyTarget
        panel.appearance = NSAppearance(named:.darkAqua)
        panel.wantsLayer = true
        panel.layer?.cornerRadius = 12
        panel.layer?.backgroundColor = NSColor(white:0.12,alpha:0.98).cgColor
        let title = NSTextField(labelWithString:"字号")
        title.frame = CGRect(x:14,y:19,width:34,height:19)
        title.textColor = .white
        panel.addSubview(title)
        slider.frame = CGRect(x:52,y:17,width:122,height:22)
        slider.target = self
        slider.action = #selector(changeSize)
        slider.isContinuous = true
        slider.refusesFirstResponder = true
        slider.setAccessibilityLabel("字号")
        panel.addSubview(slider)
        value.frame = CGRect(x:180,y:19,width:54,height:19)
        value.alignment = .right
        value.textColor = .white
        value.font = .monospacedDigitSystemFont(ofSize:13,weight:.medium)
        panel.addSubview(value)
        return panel
    }

    func toggle(_ button: NSButton) {
        if isShown { close(); return }
        guard let parent = button.window, !button.isHiddenOrHasHiddenAncestor else { return }
        let controller = NSViewController()
        let target = parent.contentView?.acceptsFirstResponder == true ? parent.contentView : nil
        controller.view = sizePanel(keyTarget: target)
        let popover = popover ?? makeToolPopover()
        self.popover = popover
        popover.contentViewController = controller
        popover.contentSize = controller.view.frame.size
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .maxY)
        if let child = controller.view.window {
            if child.level.rawValue < parent.level.rawValue { child.level = parent.level }
            child.makeFirstResponder(controller.view)
        }
    }

    func close() { popover?.close() }

    @objc private func changeSize() {
        value.stringValue = "\(Int(size)) pt"
    }

    func begin(in host: NSView, at point: CGPoint, limit: CGRect, color: NSColor,
               onCommit: @escaping (String, CGPoint, CGFloat) -> Void) {
        close()
        finish()
        guard let window = host.window else { return }
        let input = NSTextField()
        input.font = .systemFont(ofSize:size,weight:.medium)
        input.textColor = color
        input.isBordered = false
        input.drawsBackground = false
        input.focusRingType = .none
        input.placeholderString = "输入文字"
        input.usesSingleLineMode = true
        input.delegate = self
        let height = ceil(input.intrinsicContentSize.height) + 2
        let x = max(limit.minX, min(point.x, limit.maxX - 2*size))
        let y = max(limit.minY, min(point.y-height,limit.maxY-height))
        input.frame = CGRect(x:x,y:y,width:limit.maxX-x,height:height)
        input.wantsLayer = true
        input.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.24).cgColor
        input.layer?.cornerRadius = 4
        commit = onCommit
        field = input
        host.addSubview(input)
        if !window.isKeyWindow {
            NSApp.activate(ignoringOtherApps:true)
            window.makeKeyAndOrderFront(nil)
        }
        window.makeFirstResponder(input)
    }

    func finish(cancel: Bool = false) {
        guard let input = field else { return }
        let text = input.currentEditor()?.string ?? input.stringValue
        let host = input.superview
        let origin = CGPoint(x:input.frame.minX+2,y:input.frame.minY+1)
        field = nil
        input.delegate = nil
        input.removeFromSuperview()
        if !cancel && !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
            commit?(text,origin,size)
        }
        commit = nil
        if let host, host.acceptsFirstResponder { host.window?.makeFirstResponder(host) }
    }

    func controlTextDidEndEditing(_ notification: Notification) { finish() }

    func control(_ control: NSControl, textView: NSTextView,
                 doCommandBy command: Selector) -> Bool {
        if command == #selector(NSResponder.cancelOperation(_:)) { finish(cancel:true); return true }
        if command == #selector(NSResponder.insertNewline(_:)) { finish(); return true }
        return false
    }
}
