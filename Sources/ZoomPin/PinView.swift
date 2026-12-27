import AppKit

private final class PinButton: ToolbarIconButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

final class PinView: NSView {
    static let margin: CGFloat = 12
    private var scene: Scene
    private let density: CGFloat
    private let lineWidth: CGFloat
    let palette: Palette
    let textTool = TextTool()
    let strokeTool: StrokeTool
    private var tool: Tool?
    private var toolbar: NSPanel?
    private var dragOffset: CGPoint?
    private var drawing = false
    var exportImage: ((Output, NSBitmapImageRep) -> Void)?

    static func frameAround(_ rect: CGRect) -> CGRect {
        rect.insetBy(dx: -margin, dy: -margin)
    }

    init(image: NSImage, preferences: Preferences = Preferences()) {
        scene = Scene(background: image, viewport: Viewport(size: image.size))
        let bitmap = image.representations.first as? NSBitmapImageRep
        density = bitmap.map { CGFloat($0.pixelsWide) / image.size.width } ?? 1
        lineWidth = preferences.width
        palette = Palette(index: preferences.color)
        strokeTool = StrokeTool(defaultWidth: preferences.width)
        let size = Self.frameAround(CGRect(origin: .zero, size: image.size)).size
        super.init(frame: CGRect(origin: .zero, size: size))
        layerContentsRedrawPolicy = .duringViewResize
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect,
            .mouseEnteredAndExited, .cursorUpdate, .enabledDuringMouseDrag], owner: self, userInfo: nil))
    }
    required init?(coder: NSCoder) { fatalError() }

    private var imageRect: CGRect { bounds.insetBy(dx: Self.margin, dy: Self.margin) }
    private var original: CGSize { scene.viewport.size }
    private var scale: CGFloat { imageRect.width / original.width }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(dirtyRect)
        let rect = imageRect
        let radius = min(5, min(rect.width, rect.height) / 5)
        let shape = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)

        // Draw the shadow once, independently of the image and its annotations.
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 6,
                      color: NSColor.black.withAlphaComponent(0.20).cgColor)
        NSColor.white.setFill()
        shape.fill()
        ctx.restoreGState()

        let outline = NSBezierPath(roundedRect: rect.insetBy(dx: -0.5, dy: -0.5),
                                   xRadius: radius + 0.5, yRadius: radius + 0.5)
        NSColor(white: 0.52, alpha: 0.32).setStroke()
        outline.lineWidth = 1
        outline.stroke()
        NSGraphicsContext.saveGraphicsState()
        shape.addClip()
        ctx.translateBy(x: imageRect.minX, y: imageRect.minY)
        ctx.scaleBy(x: scale, y: imageRect.height / original.height)
        scene.paint()
        NSGraphicsContext.restoreGraphicsState()
    }

    var pinCursor: NSCursor {
        if dragOffset != nil { return .closedHand }
        if tool == .text { return .iBeam }
        return tool == nil ? .openHand : .crosshair
    }
    override func cursorUpdate(with event: NSEvent) { pinCursor.set() }
    override func mouseEntered(with event: NSEvent) { pinCursor.set() }
    override func mouseExited(with event: NSEvent) {
        if dragOffset == nil { NSCursor.arrow.set() }
    }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    private func source(_ event: NSEvent) -> CGPoint {
        let p = convert(event.locationInWindow, from: nil)
        return CGPoint(x: (p.x - imageRect.minX) / scale,
                       y: (p.y - imageRect.minY) * original.height / imageRect.height)
    }

    override func mouseDown(with e: NSEvent) {
        guard let window else { return }
        if e.clickCount == 2 { closePin(); return }
        window.orderFrontRegardless()
        textTool.finish()
        textTool.close()
        strokeTool.close()
        if tool == .text {
            let color = palette.color
            textTool.begin(in:self,at:convert(e.locationInWindow,from:nil),limit:imageRect,color:color) { [weak self] string, origin, size in
                guard let self else { return }
                let p = CGPoint(x:(origin.x-self.imageRect.minX)/self.scale,
                                y:(origin.y-self.imageRect.minY)*self.original.height/self.imageRect.height)
                self.scene.marks.append(Mark(tool:.text,color:color,width:size/self.scale,points:[p],text:string))
                self.needsDisplay = true
            }
        } else if let tool {
            drawing = true
            let w = StrokeTool.supports(tool) ? strokeTool.width(for: tool) : lineWidth
            let style = StrokeTool.supports(tool) ? strokeTool.style(for: tool) : .solid
            scene.marks.append(Mark(tool: tool, color: palette.color,
                                    width: w / scale, points: [source(e)], style: style))
            needsDisplay = true
        } else {
            dragOffset = e.locationInWindow
            pinCursor.set()
        }
    }

    override func mouseDragged(with e: NSEvent) {
        if let offset = dragOffset, let window {
            let p = window.convertPoint(toScreen: e.locationInWindow)
            window.setFrameOrigin(CGPoint(x: p.x - offset.x, y: p.y - offset.y))
            positionToolbar()
        } else if drawing {
            scene.marks[scene.marks.count - 1].points.append(source(e))
            needsDisplay = true
        }
    }

    override func mouseUp(with e: NSEvent) {
        dragOffset = nil
        drawing = false
        if bounds.contains(convert(e.locationInWindow, from: nil)) { pinCursor.set() }
        else { NSCursor.arrow.set() }
    }

    override func scrollWheel(with e: NSEvent) {
        guard !drawing, dragOffset == nil else { return }
        resize(to: scale * exp(e.scrollingDeltaY * (e.hasPreciseScrollingDeltas ? 0.006 : 0.1)))
    }

    private func resize(to factor: CGFloat) {
        textTool.finish()
        guard let window else { return }
        let r = window.frame
        let f = min(3, max(0.1, factor))
        let size = Self.frameAround(CGRect(x: 0, y: 0, width: max(1, original.width*f),
                                            height: max(1, original.height*f))).size
        window.setFrame(CGRect(x: r.midX-size.width/2, y: r.midY-size.height/2,
                               width: size.width, height: size.height), display: true)
        positionToolbar()
    }

    override func rightMouseDown(with e: NSEvent) {
        guard let window, !drawing, dragOffset == nil else { return }
        if toolbar != nil {
            hideToolbar()
        } else {
            let panel = makeToolbar()
            toolbar = panel
            positionToolbar()
            window.addChildWindow(panel, ordered: .above)
            panel.orderFrontRegardless()
        }
        pinCursor.set()
    }

    func hideToolbar() {
        textTool.finish()
        textTool.close()
        strokeTool.close()
        palette.close()
        tool = nil
        guard let toolbar else { return }
        toolbar.parent?.removeChildWindow(toolbar)
        toolbar.orderOut(nil)
        self.toolbar = nil
    }

    private func positionToolbar() {
        guard let toolbar, let window, let screen = window.screen ?? NSScreen.main else { return }
        let rect = window.frame.insetBy(dx: Self.margin, dy: Self.margin)
        let visible = screen.visibleFrame.insetBy(dx: 6, dy: 6)
        let size = toolbar.frame.size
        let x = max(visible.minX, min(rect.midX - size.width/2, visible.maxX - size.width))
        var y = rect.minY - size.height - 8
        if y < visible.minY { y = rect.maxY + 8 }
        if y + size.height > visible.maxY { y = visible.minY }
        toolbar.setFrameOrigin(CGPoint(x: x.rounded(), y: y.rounded()))
    }

    private func makeToolbar() -> NSPanel {
        let stack = NSStackView()
        stack.orientation = .horizontal
        stack.spacing = 2
        func add(_ symbol: String, _ title: String, _ action: Selector, tag: Int = 0) {
            let icon = TextTool.icon(symbol, title:title)
            let b = PinButton(image: icon, target: self, action: action)
            b.tag = tag
            b.isBordered = false
            b.toolTip = title
            b.setAccessibilityLabel(title)
            b.widthAnchor.constraint(equalToConstant: 30).isActive = true
            b.heightAnchor.constraint(equalToConstant: 30).isActive = true
            stack.addArrangedSubview(b)
        }
        add("hand.raised", "移动贴图", #selector(selectTool), tag: -1)
        for t in Tool.allCases { add(t.icon, t.title, #selector(selectTool), tag: t.rawValue) }
        add("square.fill", "批注颜色", #selector(togglePalette))
        add("arrow.uturn.backward", "撤销贴图批注", #selector(undoMark))
        add("1.magnifyingglass", "恢复原始大小", #selector(actualSize))
        add("doc.on.doc", "复制贴图", #selector(copyPin))
        add("square.and.arrow.down", "保存 PNG", #selector(savePin))
        add("xmark", "关闭贴图", #selector(closePin))
        updateSelection(stack)
        stack.frame = CGRect(origin: CGPoint(x: 8, y: 6), size: stack.fittingSize)
        let frame = CGRect(origin: .zero, size: CGSize(width: stack.frame.width+16, height: 42))
        let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: false)
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.appearance = NSAppearance(named: .darkAqua)
        let background = NSView(frame: frame)
        background.wantsLayer = true
        background.layer?.backgroundColor = NSColor(white: 0.13, alpha: 0.97).cgColor
        background.layer?.cornerRadius = 12
        background.layer?.borderColor = NSColor.white.withAlphaComponent(0.25).cgColor
        background.layer?.borderWidth = 1
        background.addSubview(stack)
        panel.contentView = background
        return panel
    }

    private func updateSelection(_ stack: NSStackView) {
        for case let b as PinButton in stack.arrangedSubviews {
            if b.action == #selector(selectTool) {
                b.toolSelected = b.tag == (tool?.rawValue ?? -1)
            } else if b.action == #selector(togglePalette) {
                palette.attach(to: b)
            }
        }
    }

    @objc private func selectTool(_ b: NSButton) {
        textTool.finish()
        palette.close()
        tool = Tool(rawValue: b.tag)
        if tool == .text {
            strokeTool.close()
            textTool.toggle(b)
        } else if let tool, StrokeTool.supports(tool) {
            textTool.close()
            strokeTool.toggle(for: tool, anchor: b)
        } else {
            textTool.close()
            strokeTool.close()
        }
        if let stack = b.superview as? NSStackView { updateSelection(stack) }
    }
    @objc private func togglePalette() { textTool.finish(); textTool.close(); strokeTool.close(); palette.toggle() }
    @objc private func undoMark() {
        textTool.finish()
        drawing = false
        _ = scene.marks.popLast()
        needsDisplay = true
    }
    @objc private func actualSize() { resize(to: 1) }
    @objc private func closePin() { hideToolbar(); NSCursor.arrow.set(); window?.close() }
    @objc private func copyPin() { export(.copy) }
    @objc private func savePin() { export(.save) }
    private func export(_ action: Output) {
        textTool.finish()
        // The pin's on-screen zoom and shadow never belong in the exported bitmap.
        if scene.marks.isEmpty, let image = scene.background, image.representations.count == 1,
           let bitmap = image.representations.first as? NSBitmapImageRep, bitmap.size == original {
            exportImage?(action, bitmap)
            return
        }
        guard let rep = scene.render(CGRect(origin: .zero, size: original), density: density) else {
            NSSound.beep()
            return
        }
        exportImage?(action, rep)
    }
}
