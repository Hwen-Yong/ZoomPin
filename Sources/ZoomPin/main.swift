import AppKit
import Carbon
import ScreenCaptureKit

final class KeyWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

@MainActor
final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var overlay: NSWindow?
    private var liveZoom: LiveZoomController?
    private var liveExit: LiveZoomController.Exit?
    private var pins = [NSWindow]()
    private var pinsHidden = false
    private var busy = false
    private let settings = Settings()
    private lazy var settingsPanel = SettingsPanel(settings)
    private var previous: NSRunningApplication?
    private var menuHeader: NSMenuItem?
    private var actionItems = [ShortcutAction: NSMenuItem]()
    private var disableShortcutsItem: NSMenuItem?

    private static func makeStatusIcon() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.setStroke()
            NSColor.black.setFill()

            // Tilted screenshot card
            NSGraphicsContext.saveGraphicsState()
            let cardTf = NSAffineTransform()
            cardTf.translateX(by: 9.2, yBy: 8.8)
            cardTf.rotate(byDegrees: 6)
            cardTf.concat()
            let card = NSBezierPath(roundedRect: CGRect(x: -5.8, y: -4.2, width: 11.6, height: 8.6), xRadius: 2.0, yRadius: 2.0)
            card.lineWidth = 1.45
            card.stroke()
            NSGraphicsContext.restoreGraphicsState()

            // Clear inside the loupe so the lens reads cleanly at 18pt, then stroke the ring
            let loupeRect = CGRect(x: 2.25, y: 1.95, width: 6.5, height: 6.5)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current?.compositingOperation = .clear
            NSBezierPath(ovalIn: loupeRect).fill()
            NSGraphicsContext.restoreGraphicsState()
            let loupeRing = NSBezierPath(ovalIn: loupeRect)
            loupeRing.lineWidth = 1.65
            loupeRing.stroke()

            // Diagonal pushpin at top-right
            let needle = NSBezierPath()
            needle.lineCapStyle = .round
            needle.move(to: CGPoint(x: 10.6, y: 10.2))
            needle.line(to: CGPoint(x: 13.0, y: 12.6))
            needle.lineWidth = 1.35
            needle.stroke()

            NSGraphicsContext.saveGraphicsState()
            let pinTf = NSAffineTransform()
            pinTf.translateX(by: 13.7, yBy: 13.3)
            pinTf.rotate(byDegrees: -45)
            pinTf.concat()
            NSBezierPath(roundedRect: CGRect(x: -2.6, y: -1.1, width: 5.2, height: 2.2), xRadius: 1.0, yRadius: 1.0).fill()
            NSBezierPath(roundedRect: CGRect(x: -1.5, y: 0.7, width: 3.0, height: 2.1), xRadius: 0.7, yRadius: 0.7).fill()
            NSBezierPath(roundedRect: CGRect(x: -2.2, y: 2.2, width: 4.4, height: 1.5), xRadius: 0.7, yRadius: 0.7).fill()
            NSGraphicsContext.restoreGraphicsState()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "ZoomPin"
        return image
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        status.button?.image = Self.makeStatusIcon()
        status.button?.toolTip = "ZoomPin"
        let menu = NSMenu()
        let header = menu.addItem(withTitle:"ZoomPin",action:nil,keyEquivalent:"")
        header.isEnabled = false
        menuHeader = header
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _,event,_ in
            var id = EventHotKeyID()
            let result = GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),nil,MemoryLayout<EventHotKeyID>.size,nil,&id)
            guard result == noErr else { return OSStatus(eventNotHandledErr) }
            if id.id == LiveZoomController.escapeHotKeyID {
                DispatchQueue.main.async { (NSApp.delegate as? App)?.stopLiveZoom() }
                return noErr
            }
            guard let action = ShortcutAction(hotKeyID: id.id) else { return OSStatus(eventNotHandledErr) }
            DispatchQueue.main.async { (NSApp.delegate as? App)?.perform(action) }
            return noErr
        },1,&spec,nil,nil)
        for action in [ShortcutAction.capture, .zoom, .draw, .liveZoom] {
            let item = menu.addItem(withTitle:action.title,action:#selector(chooseAction),keyEquivalent:"")
            item.image = NSImage(systemSymbolName:action.icon,accessibilityDescription:nil)
            item.target = self
            item.tag = Int(action.hotKeyID)
            actionItems[action] = item
        }
        menu.addItem(.separator())
        for action in [ShortcutAction.togglePins, .closePins] {
            let item = menu.addItem(withTitle:action.title,action:#selector(chooseAction),keyEquivalent:"")
            item.target = self
            item.tag = Int(action.hotKeyID)
            actionItems[action] = item
        }
        menu.addItem(.separator())
        let disableItem = menu.addItem(withTitle:"禁用快捷键",action:#selector(toggleDisableShortcuts),keyEquivalent:"")
        disableItem.target = self
        disableShortcutsItem = disableItem
        menu.addItem(withTitle:"设置…",action:#selector(showSettings),keyEquivalent:",").target = self
        menu.addItem(withTitle:"使用说明",action:#selector(helpPanel),keyEquivalent:"").target = self
        menu.addItem(withTitle:"退出 ZoomPin",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        status.menu = menu
        settings.updateMenu = { [weak self] in self?.refreshMenu() }
        settings.registerAll()
        if CommandLine.arguments.contains("--settings") { showSettings() }
    }

    private func refreshMenu() {
        let disabled = settings.values.shortcutsDisabled
        menuHeader?.title = disabled ? "ZoomPin（快捷键已禁用）" : "ZoomPin"
        status.button?.toolTip = disabled ? "ZoomPin（快捷键已禁用）" : "ZoomPin"
        status.button?.appearsDisabled = disabled
        disableShortcutsItem?.state = disabled ? .on : .off
        for (action, item) in actionItems {
            let baseTitle = action == .togglePins ? (pinsHidden ? "显示全部贴图" : "隐藏全部贴图") : action.title
            settings.configureMenuItem(item, for: action, title: baseTitle)
        }
    }

    @objc private func toggleDisableShortcuts() {
        settings.setShortcutsDisabled(!settings.values.shortcutsDisabled)
    }

    @objc private func showSettings() {
        NSApp.activate(ignoringOtherApps:true)
        settingsPanel.windowForDisplay().makeKeyAndOrderFront(nil)
    }

    @objc private func chooseAction(_ item: NSMenuItem) {
        guard let action = ShortcutAction(hotKeyID: UInt32(item.tag)) else { return }
        if action == .togglePins || action == .closePins {
            perform(action)
        } else {
            DispatchQueue.main.asyncAfter(deadline:.now()+0.18) { self.perform(action) }
        }
    }

    func perform(_ action: ShortcutAction) {
        switch action {
        case .capture: start(.capture)
        case .zoom: start(.zoom)
        case .draw: start(.draw)
        case .liveZoom: toggleLiveZoom()
        case .togglePins: togglePinsVisibility()
        case .closePins: closePins()
        }
    }

    @objc private func togglePinsVisibility() {
        guard !pins.isEmpty else { return }
        pinsHidden.toggle()
        for pin in pins {
            if pinsHidden {
                (pin.contentView as? PinView)?.hideToolbar()
                pin.orderOut(nil)
            } else {
                pin.orderFrontRegardless()
            }
        }
        refreshMenu()
    }

    @objc private func closePins() {
        pinsHidden = false
        for pin in pins { pin.close() }
        refreshMenu()
    }
    func windowWillClose(_ notification: Notification) {
        ((notification.object as? NSWindow)?.contentView as? PinView)?.hideToolbar()
        pins.removeAll { $0 === notification.object as? NSWindow }
        if pins.isEmpty && pinsHidden {
            pinsHidden = false
            refreshMenu()
        }
    }
    private func closeOverlay() {
        guard let window = overlay else { return }
        overlay = nil
        window.close()
        (window.contentView as? Canvas)?.discardCapture()
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        stopLiveZoom()
        closeOverlay()
    }
    func applicationWillTerminate(_ notification: Notification) { stopLiveZoom() }
    @objc private func helpPanel() {
        let scrollTip = settings.liveZoomScrollLabel.isEmpty ? "" : "，按住 \(settings.liveZoomScrollLabel) 并滚动鼠标滚轮或在触控板上滑动可实时调倍率"
        alert("ZoomPin","截图时悬停并点击可吸附窗口，拖动可自由框选，空格选全屏。框外点击可重选，框外拖动可直接重画。拖动右上角缩放手柄或在框内滚轮缩放可直接贴图。\n定格缩放时滚轮或捏合调倍率，空格拖动平移，右键显示或隐藏工具栏。进入实时缩放（Live Zoom）后可按区域截图快捷键定格放大画面，拖动框选或按空格全屏，不吸附窗口。实时画面随鼠标移动且不影响操作\(scrollTip)，按 Esc 或再按缩放快捷键退出。\n数字 1–6 换工具，H 隐藏或显示工具栏，⌘Z 撤销。\n截图和缩放可按回车复制、⌘S 保存、⌘P 贴图。\n贴图右键显示或隐藏工具栏，滚轮缩放，双击关闭。\n截图与屏幕批注可按 Esc 或右键退出。")
    }
    private func alert(_ title: String, _ text: String) {
        NSApp.activate(ignoringOtherApps:true)
        let dialog = NSAlert()
        dialog.messageText = title
        dialog.informativeText = text
        dialog.runModal()
    }

    func start(_ mode: Mode) {
        guard !busy else { return }
        if mode == .capture, let liveZoom {
            // Freeze synchronously on the main thread, before another frame or pointer event.
            guard let frozen = liveZoom.freezeForCapture() else { NSSound.beep(); return }
            previous = NSWorkspace.shared.frontmostApplication
            stopLiveZoom()
            showCanvas(.capture, on: frozen.screen, mouse: NSEvent.mouseLocation,
                       image: frozen.image, windows: [])
            return
        }
        let freezeScale = mode == .zoom ? liveZoom?.currentScale : nil
        stopLiveZoom()
        if overlay != nil { finish(nil,nil,.zero); return }
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        previous = NSWorkspace.shared.frontmostApplication
        busy = true
        Task { @MainActor [self] in
            defer { busy = false }
            let frame = screen.frame
            var image: NSImage?
            var capturedCG: CGImage?
            var windows = [CGRect]()
            if mode != .draw {
                guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
                    alert("需要屏幕录制权限","请在系统设置 → 隐私与安全性 → 屏幕与系统音频录制中允许 ZoomPin，然后退出并重新打开应用。")
                    return
                }
                do {
                    let cg = try await captureDesktop(on: screen)
                    if mode == .capture {
                        windows = captureWindows(on: screen)
                    }
                    capturedCG = cg
                    image = NSImage(cgImage:cg,size:frame.size)
                    image?.cacheMode = .never
                } catch {
                    alert("无法获取屏幕画面",error.localizedDescription)
                    return
                }
            }
            showCanvas(mode, on: screen, mouse: mouse, image: image, windows: windows,
                       capturedCG: capturedCG, freezeScale: freezeScale)
        }
    }

    private func captureWindows(on screen: NSScreen) -> [CGRect] {
        autoreleasepool {
            ScreenWindows.current(on: screen.frame, pinWindowNumbers: Set(pins.map(\.windowNumber)))
        }
    }

    private func showCanvas(_ mode: Mode, on screen: NSScreen, mouse: CGPoint, image: NSImage?,
                            windows: [CGRect], capturedCG: CGImage? = nil, freezeScale: CGFloat? = nil) {
        let frame = screen.frame
        let window = KeyWindow(contentRect:frame,styleMask:.borderless,backing:.buffered,defer:false)
        window.isReleasedWhenClosed = false
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary]
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.acceptsMouseMovedEvents = true
        let currentMouse = mode == .capture ? NSEvent.mouseLocation : mouse
        let pointer = CGPoint(x: currentMouse.x - frame.minX, y: currentMouse.y - frame.minY)
        var preferences = settings.values
        if let freezeScale { preferences.zoom = freezeScale }
        let canvas = Canvas(size:frame.size,mode:mode,image:image,pointer:pointer,preferences:preferences,windows:windows)
        canvas.finish = { [weak self] in self?.finish($0,$1,$2) }
        if mode == .zoom {
            canvas.startLiveZoom = { [weak self] scale in
                guard let self else { return }
                let target = scale > 1.01 ? scale : self.settings.values.zoom
                self.beginLiveZoom(on: screen, scale: target, initialImage: capturedCG)
            }
        }
        window.contentView = canvas
        overlay = window
        NSApp.activate(ignoringOtherApps:true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(canvas)
    }

    private func captureDesktop(on screen: NSScreen) async throws -> CGImage {
        let exit = liveExit
        try await exit?.waitForDesktop()
        let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? UInt32
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == id }) else {
            throw CocoaError(.fileReadUnknown)
        }
        let excluded = content.windows.filter { $0.windowID == exit?.windowID }
        let filter = SCContentFilter(display: display, excludingWindows: excluded)
        let config = SCStreamConfiguration()
        config.width = Int(screen.frame.width * screen.backingScaleFactor)
        config.height = Int(screen.frame.height * screen.backingScaleFactor)
        config.showsCursor = false
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
        liveExit = nil
        return image
    }

    private func toggleLiveZoom() {
        guard !busy else { return }
        if liveZoom != nil {
            stopLiveZoom()
            return
        }
        closeOverlay()
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main else { return }
        previous = NSWorkspace.shared.frontmostApplication
        busy = true
        Task { @MainActor [self] in
            defer { busy = false }
            guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else {
                alert("需要屏幕录制权限","请在系统设置 → 隐私与安全性 → 屏幕与系统音频录制中允许 ZoomPin，然后退出并重新打开应用。")
                return
            }
            do {
                let cg = try await captureDesktop(on: screen)
                beginLiveZoom(on: screen, scale: settings.values.zoom, initialImage: cg)
            } catch {
                alert("无法获取屏幕画面",error.localizedDescription)
            }
        }
    }

    private func beginLiveZoom(on screen: NSScreen, scale: CGFloat, initialImage: CGImage?) {
        closeOverlay()
        let targetScale = min(12, max(1, scale))
        let exitShortcut: String
        if settings.values.shortcutsDisabled {
            exitShortcut = ""
        } else {
            exitShortcut = settings.values.shortcut(for: .liveZoom)?.label ?? ""
        }
        let controller = LiveZoomController(
            screen: screen,
            scale: targetScale,
            initialImage: initialImage,
            shortcutLabel: exitShortcut,
            scrollModifiers: settings.values.liveZoomScrollModifiers
        )
        controller.onStop = { [weak self] in self?.stopLiveZoom() }
        liveZoom = controller
        previous?.activate(options: [])
        previous = nil
        controller.start()
    }

    func stopLiveZoom() {
        guard let controller = liveZoom else { return }
        liveZoom = nil
        liveExit = controller.stop()
    }

    private func finish(_ action: Output?, _ rep: NSBitmapImageRep?, _ rect: CGRect) {
        closeOverlay()
        defer { previous?.activate(options:[]); previous = nil }
        guard let action, let rep else { return }
        switch action {
        case .pin:
            let image = NSImage(size:rep.size)
            image.addRepresentation(rep)
            image.cacheMode = .never
            let view = PinView(image: image, preferences: settings.values)
            view.exportImage = { [weak self] in self?.exportImage($0, $1) }
            let pin = KeyWindow(contentRect:PinView.frameAround(rect),styleMask:.borderless,backing:.buffered,defer:false)
            pin.isReleasedWhenClosed = false
            pin.delegate = self
            pin.level = .floating
            pin.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary]
            pin.isOpaque = false
            pin.backgroundColor = .clear
            pin.hasShadow = false
            pin.contentView = view
            pins.append(pin)
            pin.orderFrontRegardless()
        case .copy, .save:
            exportImage(action, rep)
        }
    }

    private func exportImage(_ action: Output, _ rep: NSBitmapImageRep) {
        guard !busy else { return }
        func encodePNG() -> Data? {
            let data = autoreleasepool { rep.representation(using: .png, properties: [:]) }
            if data == nil { alert("无法生成 PNG","请重新截图。") }
            return data
        }
        if action == .copy {
            guard let data = encodePNG() else { return }
            NSPasteboard.general.clearContents()
            if !NSPasteboard.general.setData(data,forType:.png) { alert("复制失败","剪贴板不可用。") }
        } else {
            busy = true
            defer { busy = false }
            NSApp.activate(ignoringOtherApps:true)
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.png]
            panel.nameFieldStringValue = "ZoomPin-\(Int(Date().timeIntervalSince1970)).png"
            if panel.runModal() == .OK, let url = panel.url, let data = encodePNG() {
                do { try data.write(to:url,options:.atomic) }
                catch { alert("保存失败",error.localizedDescription) }
            }
        }
    }
}

let application = NSApplication.shared
application.setActivationPolicy(.accessory)
let delegate = MainActor.assumeIsolated { App() }
application.delegate = delegate
application.run()
