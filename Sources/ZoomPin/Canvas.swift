import AppKit

enum Mode: Int, CaseIterable {
    case capture, zoom, draw
    var icon: String { ["viewfinder","plus.magnifyingglass","pencil.tip"][rawValue] }
    var title: String { ["区域截图", "定格缩放", "屏幕批注"][rawValue] }
}
enum Output { case copy, save, pin }

class ToolbarIconButton: NSButton {
    var toolSelected = false {
        didSet {
            guard oldValue != toolSelected else { return }
            contentTintColor = toolSelected ? .white : nil
            setAccessibilitySelected(toolSelected)
            needsDisplay = true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        if toolSelected {
            let square = CGRect(x: bounds.midX - 15, y: bounds.midY - 15, width: 30, height: 30)
            NSColor.controlAccentColor.setFill()
            NSBezierPath(roundedRect: square, xRadius: 6, yRadius: 6).fill()
        }
        super.draw(dirtyRect)
    }
}

// System tooltips can appear behind the screen-level overlay.
final class ToolButton: ToolbarIconButton {
    var hover: ((ToolButton, Bool) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        addTrackingArea(NSTrackingArea(rect: .zero,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self, userInfo: nil))
    }

    required init?(coder: NSCoder) { fatalError() }
    override func mouseEntered(with event: NSEvent) {
        super.mouseEntered(with: event)
        hover?(self, true)
    }
    override func mouseExited(with event: NSEvent) {
        super.mouseExited(with: event)
        hover?(self, false)
    }
}

private final class HoverLabel: NSTextField {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let text = attributedStringValue
        let size = text.size()
        text.draw(at: NSPoint(x: round((bounds.width - size.width) / 2),
                              y: round((bounds.height - size.height) / 2)))
    }
}

final class Canvas: NSView {
    private let mode: Mode
    private var scene: Scene
    private let windows: [CGRect]
    private var hoveredWindow: CGRect?
    private var snapCandidate: CGRect?
    private var area: CGRect?
    private var start: CGPoint?
    private var pan: CGPoint?
    private var moveButton: ToolButton?
    private var moving = false
    private var grabOffset: CGPoint?
    private var resizeStart: CGPoint?
    private var preview: CGRect?
    private var resizeAnchor: CGPoint?
    private var barWasHidden = false
    private var drawing = false
    private var space = false
    private let preferences: Preferences
    private var tool = Tool.pen
    let palette: Palette
    let textTool = TextTool()
    let strokeTool: StrokeTool
    private lazy var bar = NSVisualEffectView()
    private lazy var stack = NSStackView()
    private var buttons = [ToolButton]()
    private lazy var hintLabel = HoverLabel(labelWithString: "")
    private weak var hovered: ToolButton?
    private lazy var ratio = NSTextField(labelWithString: "")
    var finish: (Output?,NSBitmapImageRep?,CGRect) -> Void = { _,_,_ in }
    var startLiveZoom: ((CGFloat) -> Void)?
    var selection: CGRect? { area }
    var snappedWindow: CGRect? { hoveredWindow }

    init(size: CGSize, mode: Mode, image: NSImage?, pointer: CGPoint, preferences: Preferences = Preferences(), windows: [CGRect] = []) {
        self.preferences = preferences
        self.windows = mode == .capture ? windows : []
        tool = Tool(rawValue: preferences.tool) ?? .pen
        palette = Palette(index: preferences.color)
        strokeTool = StrokeTool(defaultWidth: preferences.width)
        self.mode = mode
        scene = Scene(background: image, viewport: Viewport(size: size))
        super.init(frame: CGRect(origin: .zero, size: size))
        if mode == .zoom { scene.viewport.zoom(preferences.zoom, at: pointer) }
        if mode != .capture { area = bounds }
        if mode == .capture {
            addTrackingArea(NSTrackingArea(rect: .zero,
                options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self, userInfo: nil))
            hoveredWindow = windowRect(at: pointer)
        }
        positionBar()
    }
    required init?(coder: NSCoder) { fatalError() }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func button(_ icon: String, _ title: String, _ action: Selector, tag: Int = 0) -> ToolButton {
        let image = TextTool.icon(icon, title:title)
        let b = ToolButton(image: image, target: self, action: action)
        b.isBordered = false
        b.setAccessibilityLabel(title)
        b.hover = { [weak self] button, inside in
            guard let self else { return }
            if inside && !self.bar.isHidden && !self.palette.isShown && !self.textTool.isShown && !self.strokeTool.isShown {
                self.showHint(title, for: button)
            } else if self.hovered === button {
                self.hideHint()
            }
        }
        b.tag = tag
        b.widthAnchor.constraint(equalToConstant: 30).isActive = true
        b.heightAnchor.constraint(equalToConstant: 32).isActive = true
        stack.addArrangedSubview(b)
        return b
    }

    private func showHint(_ title: String, for button: ToolButton) {
        hovered = button
        hintLabel.attributedStringValue = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium), .foregroundColor: NSColor.white
        ])
        let width = ceil(hintLabel.intrinsicContentSize.width) + 20
        let height: CGFloat = 26
        let center = button.convert(button.bounds, to: self).midX
        let x = max(6, min(center - width / 2, bounds.width - width - 6))
        let below = bar.frame.minY - height - 6
        let y = below >= 6 ? below : bar.frame.maxY + 6
        hintLabel.frame = CGRect(x: x.rounded(), y: y, width: width, height: height)
        hintLabel.isHidden = false
    }

    private func hideHint() {
        hovered = nil
        hintLabel.isHidden = true
    }

    private func ensureBar() {
        guard buttons.isEmpty else { return }
        bar.isHidden = area == nil
        bar.appearance = NSAppearance(named: .darkAqua)
        bar.material = .hudWindow
        bar.state = .active
        bar.blendingMode = .withinWindow
        bar.wantsLayer = true
        bar.layer?.cornerRadius = 13
        bar.layer?.masksToBounds = true
        bar.layer?.borderColor = NSColor.white.withAlphaComponent(0.22).cgColor
        bar.layer?.borderWidth = 1
        addSubview(bar)
        hintLabel.isHidden = true
        hintLabel.wantsLayer = true
        hintLabel.layer?.backgroundColor = NSColor(white: 0.10, alpha: 0.96).cgColor
        hintLabel.layer?.cornerRadius = 7
        hintLabel.layer?.borderColor = NSColor.white.withAlphaComponent(0.25).cgColor
        hintLabel.layer?.borderWidth = 1
        addSubview(hintLabel)
        bar.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.48).cgColor
        stack.orientation = .horizontal
        stack.spacing = 3
        bar.addSubview(stack)
        if mode == .zoom {
            ratio.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            ratio.alignment = .center
            ratio.widthAnchor.constraint(equalToConstant: 48).isActive = true
            ratio.stringValue = String(format: "%.1f×", preferences.zoom)
            stack.addArrangedSubview(ratio)
            _ = button("livephoto", "Live Zoom  实时缩放", #selector(enterLiveZoom))
        }
        if mode == .capture {
            moveButton = button("hand.raised", "移动选区", #selector(selectTool), tag: -1)
        }
        for t in Tool.allCases {
            buttons.append(button(t.icon, t.title + "  \(t.rawValue+1)", #selector(selectTool), tag: t.rawValue))
        }
        updateTools()
        palette.attach(to: button("square.fill", "批注颜色", #selector(togglePalette)))
        _ = button("arrow.uturn.backward","撤销  ⌘Z",#selector(undoMark))
        _ = button("trash","清空批注",#selector(clearMarks))
        if mode != .draw {
            _ = button("pin","贴到屏幕  ⌘P",#selector(pinImage))
            _ = button("square.and.arrow.down","保存 PNG  ⌘S",#selector(saveImage))
            button("doc.on.doc","复制  ⌘C / 回车",#selector(copyImage)).contentTintColor = .systemMint
        }
        _ = button("xmark","退出  Esc",#selector(exitMode))
        stack.frame = CGRect(origin: CGPoint(x: 9,y: 6),size: stack.fittingSize)
        bar.frame.size = CGSize(width: stack.frame.width+18,height: stack.frame.height+12)
    }

    private func positionBar() {
        window?.invalidateCursorRects(for: self)
        guard area != nil || !buttons.isEmpty else { return }
        ensureBar()
        hideHint()
        bar.isHidden = area == nil
        guard let r = area else { return }
        let x = min(bounds.width-bar.frame.width-8, max(8,r.midX-bar.frame.width/2))
        var y = r.minY-bar.frame.height-12
        if y < 8 { y = r.maxY+12 }
        if y+bar.frame.height > bounds.height-8 { y = 26 }
        bar.setFrameOrigin(CGPoint(x: x.rounded(),y: y.rounded()))
    }

    private func updateTools() {
        moveButton?.toolSelected = moving
        for b in buttons { b.toolSelected = !moving && b.tag == tool.rawValue }
    }

    @objc private func selectTool(_ b: NSButton) {
        textTool.finish()
        palette.close()
        moving = mode == .capture && b.tag == -1
        if let selected = Tool(rawValue: b.tag) { tool = selected }
        window?.invalidateCursorRects(for:self)
        updateTools()
        window?.makeFirstResponder(self)
        hideHint()
        if !moving && tool == .text {
            strokeTool.close()
            textTool.toggle(b)
        } else if !moving && StrokeTool.supports(tool) {
            textTool.close()
            strokeTool.toggle(for: tool, anchor: b)
        } else {
            textTool.close()
            strokeTool.close()
            window?.makeKey()
            window?.makeFirstResponder(self)
        }
    }
    @objc private func togglePalette() {
        hideHint()
        textTool.finish()
        textTool.close()
        strokeTool.close()
        palette.toggle()
    }
    @objc private func undoMark() { textTool.finish(); drawing = false; _ = scene.marks.popLast(); needsDisplay = true }
    @objc private func clearMarks() { textTool.finish(); drawing = false; scene.marks.removeAll(); needsDisplay = true }
    @objc private func enterLiveZoom() {
        textTool.finish()
        textTool.close()
        strokeTool.close()
        palette.close()
        hideHint()
        startLiveZoom?(scene.viewport.scale)
    }
    // The export button's call stack can keep this canvas alive throughout a modal save panel.
    func discardCapture() {
        scene.background = nil
        startLiveZoom = nil
    }

    @objc private func exitMode() { finish(nil,nil,.zero) }
    @objc private func pinImage() { export(.pin) }
    @objc private func saveImage() { export(.save) }
    @objc private func copyImage() { export(.copy) }

    private func export(_ action: Output, destination: CGRect? = nil) {
        textTool.finish()
        guard mode != .draw, let rect = area ?? hoveredWindow, let window else { return }
        guard let rep = scene.render(rect, density: window.backingScaleFactor) else { NSSound.beep(); return }
        finish(action,rep,window.convertToScreen(destination ?? rect))
    }

    private func windowRect(at p: CGPoint) -> CGRect? {
        guard bounds.contains(p) else { return nil }
        return windows.first { $0.contains(p) }
    }

    private func updateHoveredWindow(at p: CGPoint) {
        let next = windowRect(at: p)
        if next != hoveredWindow {
            hoveredWindow = next
            needsDisplay = true
        }
    }

    // The crop stays in source coordinates. Only its on-screen destination changes.
    var resizeHandle: CGRect? {
        guard mode == .capture, start == nil, let r = preview ?? area else { return nil }
        // Leave more room for the pointer than the visible corner stroke.
        return CGRect(x: r.maxX - 18, y: r.maxY - 18, width: 28, height: 28).intersection(bounds)
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        if moving, let area {
            addCursorRect(area, cursor: grabOffset == nil ? .openHand : .closedHand)
            if !bar.isHidden { addCursorRect(bar.frame, cursor: .arrow) }
        }
        guard let handle = resizeHandle else { return }
        if #available(macOS 15, *) {
            addCursorRect(handle, cursor: .frameResize(position: .topRight, directions: .all))
        } else {
            addCursorRect(handle, cursor: .openHand)
        }
    }

    private func drawHandle() {
        guard start == nil, let r = preview ?? area else { return }
        let length = min(16, min(r.width, r.height) * 0.5)
        let x = min(bounds.maxX - 1.5, r.maxX + 0.5)
        let y = min(bounds.maxY - 1.5, r.maxY + 0.5)
        let corner = NSBezierPath()
        corner.move(to: CGPoint(x: x - length, y: y))
        corner.line(to: CGPoint(x: x, y: y))
        corner.line(to: CGPoint(x: x, y: y - length))
        corner.lineWidth = 3
        corner.lineCapStyle = .round
        corner.lineJoinStyle = .round
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current?.cgContext.setShadow(offset: CGSize(width: 0, height: -0.5),
            blur: 2, color: NSColor.black.withAlphaComponent(0.65).cgColor)
        NSColor.white.withAlphaComponent(0.95).setStroke()
        corner.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawSnapOutline(_ rect: CGRect) {
        let outline = NSBezierPath(rect: rect.insetBy(dx: 1, dy: 1))
        outline.lineWidth = 2
        NSColor.controlAccentColor.withAlphaComponent(0.92).setStroke()
        outline.stroke()
    }

    private func drawCaptureHint() {
        let hint = (windows.isEmpty
            ? "拖动框选   ·   空格全屏   ·   Esc 退出"
            : "点击吸附窗口   ·   拖动框选   ·   空格全屏   ·   Esc 退出") as NSString
        let style: [NSAttributedString.Key: Any] = [
            .foregroundColor: NSColor.white,
            .font: NSFont.systemFont(ofSize: 15, weight: .medium)
        ]
        let s = hint.size(withAttributes: style)
        let y = windows.isEmpty ? bounds.midY : max(36, bounds.minY + 36)
        let box = CGRect(x: bounds.midX - s.width / 2, y: y, width: s.width, height: s.height)
        NSColor.black.withAlphaComponent(0.68).setFill()
        NSBezierPath(roundedRect: box.insetBy(dx: -18, dy: -11), xRadius: 12, yRadius: 12).fill()
        hint.draw(in: box, withAttributes: style)
    }

    private func updatePreview(scale: CGFloat, anchor: CGPoint) {
        guard let area else { return }
        if preview == nil {
            barWasHidden = bar.isHidden
            bar.isHidden = true
            hideHint()
        }
        let f = min(3, max(0.1, scale))
        preview = CGRect(x: anchor.x + (area.minX - anchor.x) * f,
                         y: anchor.y + (area.minY - anchor.y) * f,
                         width: max(1,area.width*f), height: max(1,area.height*f))
        needsDisplay = true
    }

    private func finishResize(cancelled: Bool = false) {
        let target = preview
        resizeStart = nil
        resizeAnchor = nil
        preview = nil
        guard let target, let area else { return }
        bar.isHidden = barWasHidden
        needsDisplay = true
        window?.invalidateCursorRects(for: self)
        if !cancelled && abs(target.width - area.width) + abs(target.height - area.height) > 0.01 {
            export(.pin, destination: target)
        }
    }

    func scaleSelection(by factor: CGFloat, at p: CGPoint, phase: NSEvent.Phase) {
        guard mode == .capture, let area, start == nil, resizeStart == nil, grabOffset == nil,
              !drawing, !palette.isShown, !strokeTool.isShown else { return }
        if phase.contains(.cancelled) { finishResize(cancelled: true); return }
        if factor != 1 {
            guard resizeAnchor != nil || area.contains(p) || resizeHandle?.contains(p) == true else { return }
            let anchor = resizeAnchor ?? (area.contains(p) ? p : area.origin)
            resizeAnchor = anchor
            updatePreview(scale: (preview ?? area).width / area.width * factor, anchor: anchor)
        }
        if phase.isEmpty || phase.contains(.ended) { finishResize() }
    }

    override func draw(_ dirtyRect: NSRect) {
        if mode == .draw {
            NSColor.black.withAlphaComponent(0.01).setFill()
            bounds.fill(using: .copy)
        }
        if mode == .capture, let area {
            // Keep the original display visible outside the crop, without stray ink.
            scene.background?.draw(in: bounds)
            NSGraphicsContext.saveGraphicsState()
            if let preview {
                NSBezierPath(rect: preview).addClip()
                let ctx = NSGraphicsContext.current!.cgContext
                ctx.translateBy(x: preview.minX, y: preview.minY)
                ctx.scaleBy(x: preview.width / area.width, y: preview.height / area.height)
                ctx.translateBy(x: -area.minX, y: -area.minY)
                scene.background?.draw(in: bounds)
            } else {
                NSBezierPath(rect: area).addClip()
            }
            scene.marks.forEach { $0.paint() }
            NSGraphicsContext.restoreGraphicsState()
        } else {
            scene.paint()
        }
        guard mode == .capture else { return }
        let snapped = (area == nil && preview == nil) ? (snapCandidate ?? (start == nil ? hoveredWindow : nil)) : nil
        let cutout = preview ?? area ?? snapped
        let mask = NSBezierPath(rect: bounds)
        mask.windingRule = .evenOdd
        if let cutout { mask.appendRect(cutout) }
        NSColor.black.withAlphaComponent(0.46).setFill()
        mask.fill()
        if let cutout {
            // Clip the shadow to the dimmed exterior so the crop remains unchanged.
            NSGraphicsContext.saveGraphicsState()
            mask.addClip()
            NSGraphicsContext.current?.cgContext.setShadow(offset: CGSize(width: 0, height: -2),
                blur: 10, color: NSColor.black.withAlphaComponent(0.42).cgColor)
            NSColor.black.setFill()
            cutout.fill()
            NSGraphicsContext.restoreGraphicsState()
        }
        if preview != nil || area != nil {
            drawHandle()
        } else {
            if let snapped { drawSnapOutline(snapped) }
            drawCaptureHint()
        }
    }

    private func point(_ e: NSEvent) -> CGPoint { convert(e.locationInWindow, from: nil) }

    override func mouseMoved(with e: NSEvent) {
        guard mode == .capture, area == nil, start == nil else { return }
        updateHoveredWindow(at: point(e))
    }

    override func mouseExited(with e: NSEvent) {
        guard mode == .capture, area == nil, start == nil, hoveredWindow != nil else { return }
        hoveredWindow = nil
        needsDisplay = true
    }

    override func mouseDown(with e: NSEvent) {
        let p = point(e)
        textTool.finish()
        textTool.close()
        strokeTool.close()
        if resizeHandle?.contains(p) == true {
            resizeStart = p
        } else if mode == .capture && !(area?.contains(p) ?? false) {
            let hadArea = area != nil
            start = p
            snapCandidate = hadArea ? nil : windowRect(at: p)
            area = nil
            clearMarks()
            positionBar()
        } else if moving, let area {
            grabOffset = CGPoint(x:p.x-area.minX, y:p.y-area.minY)
            NSCursor.closedHand.set()
        } else if space && mode == .zoom {
            pan = p
        } else if tool == .text {
            let color = palette.color
            textTool.begin(in:self, at:p, limit:area ?? bounds, color:color) { [weak self] string, origin, size in
                guard let self else { return }
                let viewport = self.scene.viewport
                self.scene.marks.append(Mark(tool:.text,color:color,width:size/viewport.scale,
                                             points:[viewport.source(origin)],text:string))
                self.needsDisplay = true
            }
        } else {
            drawing = true
            let strokeWidth = StrokeTool.supports(tool) ? strokeTool.width(for: tool) : preferences.width
            let lineStyle = StrokeTool.supports(tool) ? strokeTool.style(for: tool) : .solid
            scene.marks.append(Mark(tool: tool,color: palette.color,width: strokeWidth/scene.viewport.scale,points: [scene.viewport.source(p)],style: lineStyle))
            needsDisplay = true
        }
    }

    override func mouseDragged(with e: NSEvent) {
        let p = point(e)
        if let grabOffset, let old = area {
            let x = min(bounds.width-old.width, max(0,(p.x-grabOffset.x).rounded()))
            let y = min(bounds.height-old.height, max(0,(p.y-grabOffset.y).rounded()))
            let dx = x-old.minX, dy = y-old.minY
            guard dx != 0 || dy != 0 else { return }
            area = old.offsetBy(dx:dx,dy:dy)
            // Keep annotations at the same position within the new crop.
            for i in scene.marks.indices {
                for j in scene.marks[i].points.indices {
                    scene.marks[i].points[j].x += dx
                    scene.marks[i].points[j].y += dy
                }
            }
            positionBar()
            NSCursor.closedHand.set()
        } else if let resizeStart, let area {
            let dx = p.x - resizeStart.x, dy = p.y - resizeStart.y
            if preview != nil || hypot(dx,dy) >= 3 {
                let delta = (dx * area.width + dy * area.height) /
                    (area.width * area.width + area.height * area.height)
                updatePreview(scale: 1 + delta, anchor: area.origin)
            }
        } else if let start {
            if snapCandidate != nil && hypot(p.x - start.x, p.y - start.y) < 3 { return }
            snapCandidate = nil
            hoveredWindow = nil
            area = between(start,p).integral.intersection(bounds)
        } else if let old = pan {
            let o = scene.viewport.offset
            scene.viewport.move(to: CGPoint(x:o.x+p.x-old.x,y:o.y+p.y-old.y))
            pan = p
        } else if drawing {
            scene.marks[scene.marks.count-1].points.append(scene.viewport.source(p))
        }
        needsDisplay = true
    }

    override func mouseUp(with e: NSEvent) {
        if grabOffset != nil {
            mouseDragged(with:e)
            grabOffset = nil
            window?.invalidateCursorRects(for:self)
            if area?.contains(point(e)) == true { NSCursor.openHand.set() }
            else { NSCursor.arrow.set() }
            return
        }
        if resizeStart != nil {
            mouseDragged(with: e)
            finishResize()
            return
        }
        if let start {
            let p = point(e)
            if let candidate = snapCandidate, hypot(p.x - start.x, p.y - start.y) < 3 {
                area = candidate
                hoveredWindow = nil
            } else {
                mouseDragged(with: e)
                if let r = area, r.width < 3 || r.height < 3 { area = nil }
            }
            self.start = nil
            snapCandidate = nil
            if area == nil { updateHoveredWindow(at: p) }
            positionBar()
            needsDisplay = true
        }
        drawing = false
        pan = nil
    }
    private func toggleBar() {
        guard area != nil else { return }
        if !bar.isHidden {
            textTool.finish()
            textTool.close()
            strokeTool.close()
            palette.close()
            hideHint()
        }
        bar.isHidden.toggle()
        window?.invalidateCursorRects(for: self)
    }

    override func rightMouseDown(with event: NSEvent) {
        if mode == .zoom {
            guard !drawing, pan == nil else { return }
            toggleBar()
        } else {
            exitMode()
        }
    }
    private func zoom(_ factor: CGFloat, _ p: CGPoint) {
        guard mode == .zoom, !drawing else { return }
        scene.viewport.zoom(factor, at:p)
        ratio.stringValue = String(format:"%.1f×",scene.viewport.scale)
        needsDisplay = true
    }
    override func scrollWheel(with e: NSEvent) {
        guard !textTool.isEditing else { return }
        let factor = exp(e.scrollingDeltaY * (e.hasPreciseScrollingDeltas ? 0.007 : 0.14))
        if mode == .capture {
            if e.momentumPhase.isEmpty { scaleSelection(by: factor, at: point(e), phase: e.phase) }
        } else { zoom(factor, point(e)) }
    }
    override func magnify(with e: NSEvent) {
        guard !textTool.isEditing else { return }
        if mode == .capture { scaleSelection(by: 1 + e.magnification, at: point(e), phase: e.phase) }
        else { zoom(1 + e.magnification, point(e)) }
    }
    override func performKeyEquivalent(with e: NSEvent) -> Bool {
        if textTool.isEditing, let editor = window?.firstResponder as? NSTextView {
            if e.modifierFlags.contains(.command) {
                switch e.charactersIgnoringModifiers {
                case "a": editor.selectAll(nil)
                case "c": editor.copy(nil)
                case "x": editor.cut(nil)
                case "v": editor.pasteAsPlainText(nil)
                case "z": editor.undoManager?.undo()
                default: return false
                }
                return true
            }
            return false
        }
        guard e.modifierFlags.contains(.command) else { return super.performKeyEquivalent(with:e) }
        switch e.charactersIgnoringModifiers {
        case "z": undoMark()
        case "c": copyImage()
        case "s": saveImage()
        case "p": pinImage()
        default: return super.performKeyEquivalent(with:e)
        }
        return true
    }
    override func keyDown(with e: NSEvent) {
        if e.modifierFlags.contains(.command), performKeyEquivalent(with:e) { return }
        switch e.keyCode {
        case 53: exitMode()
        case 36: copyImage()
        case 51: undoMark()
        case 49:
            if area == nil && start == nil {
                area = bounds
                hoveredWindow = nil
                snapCandidate = nil
                positionBar()
                needsDisplay = true
            }
            space = true
        default:
            let key = e.charactersIgnoringModifiers ?? ""
            if key == "h" && area != nil { toggleBar() }
            if let n = Int(key), let t = Tool(rawValue:n-1) {
                ensureBar()
                selectTool(buttons[t.rawValue])
            }
        }
    }
    override func keyUp(with e: NSEvent) { if e.keyCode == 49 { space = false } }
}
