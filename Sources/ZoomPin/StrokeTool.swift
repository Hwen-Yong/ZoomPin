import AppKit

final class PopoverKeyView: NSView {
    weak var keyTarget: NSResponder?

    override var acceptsFirstResponder: Bool { true }

    override func keyDown(with event: NSEvent) {
        if let keyTarget { keyTarget.keyDown(with: event) }
        else { super.keyDown(with: event) }
    }

    override func keyUp(with event: NSEvent) {
        if let keyTarget { keyTarget.keyUp(with: event) }
        else { super.keyUp(with: event) }
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if let view = keyTarget as? NSView, view.performKeyEquivalent(with: event) { return true }
        return super.performKeyEquivalent(with: event)
    }
}

private final class StyleChoiceButton: NSButton {
    let lineStyle: LineStyle
    var styleSelected = false { didSet { needsDisplay = true } }

    init(style: LineStyle, target: AnyObject?, action: Selector) {
        self.lineStyle = style
        super.init(frame: .zero)
        self.target = target
        self.action = action
        self.tag = style.rawValue
        isBordered = false
        title = ""
        setAccessibilityLabel(style.title)
    }

    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let bg = NSBezierPath(roundedRect: bounds, xRadius: 5.5, yRadius: 5.5)
        if styleSelected {
            NSColor.controlAccentColor.setFill()
        } else {
            NSColor.white.withAlphaComponent(0.08).setFill()
        }
        bg.fill()

        let y = bounds.midY
        let stroke = NSBezierPath()
        stroke.lineCapStyle = .round
        NSColor.white.withAlphaComponent(styleSelected ? 1.0 : 0.88).setStroke()
        switch lineStyle {
        case .solid:
            stroke.lineWidth = 2.0
            stroke.move(to: CGPoint(x: 5, y: y))
            stroke.line(to: CGPoint(x: bounds.width - 5, y: y))
        case .dashed:
            stroke.lineWidth = 1.9
            for (x1, x2) in [(4.5, 8.0), (12.25, 15.75), (20.0, 23.5)] as [(CGFloat, CGFloat)] {
                stroke.move(to: CGPoint(x: x1, y: y))
                stroke.line(to: CGPoint(x: x2, y: y))
            }
        case .dotted:
            stroke.lineWidth = 2.2
            for x in [5.5, 11.17, 16.83, 22.5] as [CGFloat] {
                stroke.move(to: CGPoint(x: x, y: y))
                stroke.line(to: CGPoint(x: x + 0.01, y: y))
            }
        }
        stroke.stroke()
    }
}

/// Shared stroke width & line-style popover for Pen and Arrow tools.
@MainActor
final class StrokeTool: NSObject {
    static let supportedTools: Set<Tool> = [.pen, .arrow]

    private var popover: NSPopover?
    private let defaultWidth: CGFloat
    private var widths: [Tool: CGFloat]
    private var styles: [Tool: LineStyle]
    private var activeTool: Tool = .pen
    private var slider: NSSlider?
    private var valueLabel: NSTextField?
    private var styleButtons = [StyleChoiceButton]()

    var isShown: Bool { popover?.isShown == true }
    var currentTool: Tool { activeTool }
    var styleChoices: [NSButton] { styleButtons }
    var widthSlider: NSSlider? { slider }

    init(defaultWidth: CGFloat) {
        let clamped = min(16, max(1, defaultWidth.rounded()))
        self.defaultWidth = clamped
        widths = [.pen: clamped, .arrow: clamped]
        styles = [.pen: .solid, .arrow: .solid]
        super.init()
    }

    static func supports(_ tool: Tool) -> Bool { supportedTools.contains(tool) }

    func width(for tool: Tool) -> CGFloat { widths[tool] ?? defaultWidth }
    func style(for tool: Tool) -> LineStyle { styles[tool] ?? .solid }

    func setWidth(_ width: CGFloat, for tool: Tool) {
        let clamped = min(16, max(1, width.rounded()))
        widths[tool] = clamped
        if tool == activeTool {
            slider?.doubleValue = Double(clamped)
            valueLabel?.stringValue = "\(Int(clamped)) pt"
        }
    }

    func setStyle(_ style: LineStyle, for tool: Tool) {
        styles[tool] = style
        if tool == activeTool { updateStyleButtons() }
    }

    func panel(for tool: Tool, keyTarget: NSResponder? = nil) -> NSView {
        activeTool = tool
        let panel = PopoverKeyView(frame: NSRect(x: 0, y: 0, width: 222, height: 34))
        panel.keyTarget = keyTarget
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.wantsLayer = true
        panel.layer?.cornerRadius = 9
        panel.layer?.backgroundColor = NSColor(white: 0.12, alpha: 0.98).cgColor

        let currentWidth = width(for: tool)
        let s = NSSlider(value: Double(currentWidth), minValue: 1, maxValue: 16,
                         target: self, action: #selector(changeWidth))
        s.controlSize = .small
        s.refusesFirstResponder = true
        s.frame = CGRect(x: 10, y: 9, width: 68, height: 16)
        s.isContinuous = true
        s.setAccessibilityLabel("线条粗细")
        panel.addSubview(s)
        slider = s

        let v = NSTextField(labelWithString: "\(Int(currentWidth)) pt")
        v.frame = CGRect(x: 80, y: 10, width: 30, height: 15)
        v.alignment = .right
        v.textColor = .white
        v.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        panel.addSubview(v)
        valueLabel = v

        let divider = NSView(frame: CGRect(x: 116, y: 9, width: 1, height: 16))
        divider.wantsLayer = true
        divider.layer?.backgroundColor = NSColor.white.withAlphaComponent(0.18).cgColor
        panel.addSubview(divider)

        styleButtons.removeAll()
        let buttonWidth: CGFloat = 28
        let spacing: CGFloat = 3
        for (i, lineStyle) in LineStyle.allCases.enumerated() {
            let b = StyleChoiceButton(style: lineStyle, target: self, action: #selector(chooseStyle))
            b.refusesFirstResponder = true
            b.frame = CGRect(x: 123 + CGFloat(i) * (buttonWidth + spacing), y: 5, width: buttonWidth, height: 24)
            b.toolTip = lineStyle.title
            panel.addSubview(b)
            styleButtons.append(b)
        }
        updateStyleButtons()
        return panel
    }

    func toggle(for tool: Tool, anchor button: NSButton) {
        guard Self.supports(tool) else { close(); return }
        if isShown && activeTool == tool { close(); return }
        if isShown { close() }
        guard let parent = button.window, !button.isHiddenOrHasHiddenAncestor else { return }
        let controller = NSViewController()
        let target = parent.contentView?.acceptsFirstResponder == true ? parent.contentView : nil
        controller.view = panel(for: tool, keyTarget: target)
        let popover = popover ?? makeToolPopover()
        self.popover = popover
        popover.contentViewController = controller
        popover.contentSize = controller.view.frame.size
        let rect = parent.convertToScreen(button.convert(button.bounds, to: nil))
        let bottom = parent.screen?.frame.minY ?? 0
        let belowEdge: NSRectEdge = button.isFlipped ? .maxY : .minY
        let aboveEdge: NSRectEdge = button.isFlipped ? .minY : .maxY
        let edge: NSRectEdge = rect.minY - bottom > popover.contentSize.height + 26 ? belowEdge : aboveEdge
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: edge)
        if let child = controller.view.window {
            if child.level.rawValue < parent.level.rawValue { child.level = parent.level }
            child.makeFirstResponder(controller.view)
        }
    }

    func close() { popover?.close() }

    private func updateStyleButtons() {
        let current = style(for: activeTool)
        for b in styleButtons {
            let selected = b.lineStyle == current
            b.styleSelected = selected
            b.setAccessibilitySelected(selected)
        }
    }

    @objc private func changeWidth(_ sender: NSSlider) {
        let w = min(16, max(1, CGFloat(sender.doubleValue.rounded())))
        widths[activeTool] = w
        valueLabel?.stringValue = "\(Int(w)) pt"
    }

    @objc private func chooseStyle(_ sender: NSButton) {
        guard let chosen = LineStyle(rawValue: sender.tag) else { return }
        styles[activeTool] = chosen
        updateStyleButtons()
    }
}
