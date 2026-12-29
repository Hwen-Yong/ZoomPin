import AppKit
import Carbon
import CoreMedia
import CoreVideo
import VideoToolbox
import ScreenCaptureKit

final class LiveZoomView: NSView {
    private(set) var viewport: Viewport
    private let imageLayer = CALayer()
    private var displayedBuffer: CVPixelBuffer?
    private var initialFrame: CGImage?
    private let toast = NSTextField(labelWithString: "")
    private var fadeWorkItem: DispatchWorkItem?

    var contentFrame: CGRect { imageLayer.frame }

    init(size: CGSize, scale: CGFloat, pointer: CGPoint, initialImage: CGImage?, hint: String) {
        viewport = Viewport(size: size)
        viewport.zoom(scale, at: pointer)
        viewport.follow(pointer)
        super.init(frame: CGRect(origin: .zero, size: size))
        wantsLayer = true
        layer?.masksToBounds = true

        imageLayer.contentsGravity = .resize
        imageLayer.magnificationFilter = .linear
        initialFrame = initialImage
        imageLayer.contents = initialImage
        layer?.addSublayer(imageLayer)
        applyViewport()

        toast.alignment = .center
        toast.wantsLayer = true
        toast.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.72).cgColor
        toast.layer?.cornerRadius = 11
        toast.layer?.borderColor = NSColor.white.withAlphaComponent(0.22).cgColor
        toast.layer?.borderWidth = 1
        toast.isHidden = true
        addSubview(toast)

        if !hint.isEmpty {
            updateToastLayout(hint)
            toast.isHidden = false
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    private func updateToastLayout(_ text: String) {
        toast.attributedStringValue = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 14, weight: .medium),
            .foregroundColor: NSColor.white
        ])
        let s = toast.attributedStringValue.size()
        let w = ceil(s.width) + 32
        let h = ceil(s.height) + 18
        toast.frame = CGRect(x: round((bounds.width - w) / 2), y: 36, width: w, height: h)
    }

    func showToast(_ text: String, duration: TimeInterval = 1.8) {
        guard !text.isEmpty else { return }
        fadeWorkItem?.cancel()
        updateToastLayout(text)
        toast.isHidden = false
        toast.alphaValue = 1
        scheduleToastFade(after: duration)
    }

    func scheduleToastFade(after delay: TimeInterval = 1.8) {
        guard !toast.isHidden else { return }
        fadeWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.35
                self.toast.animator().alphaValue = 0
            }
        }
        fadeWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
    }

    func follow(_ point: CGPoint) {
        let old = viewport.offset
        viewport.follow(point)
        guard viewport.offset != old else { return }
        applyViewport()
    }

    @discardableResult
    func zoom(by factor: CGFloat, at point: CGPoint) -> CGFloat {
        let oldScale = viewport.scale
        let oldOffset = viewport.offset
        viewport.zoom(factor, at: point)
        viewport.follow(point)
        if viewport.scale != oldScale || viewport.offset != oldOffset {
            applyViewport()
        }
        return viewport.scale
    }

    // Retain the displayed buffer, not an extra bitmap per frame. Convert only on capture.
    func display(_ buffer: CVPixelBuffer) {
        guard let surface = CVPixelBufferGetIOSurface(buffer)?.takeUnretainedValue() else { return }
        displayedBuffer = buffer
        initialFrame = nil
        setContents(surface)
    }

    func updateFrame(_ image: CGImage?) {
        displayedBuffer = nil
        initialFrame = image
        setContents(image)
    }

    func frozenImage(density: CGFloat) -> NSImage? {
        var source = initialFrame
        if let displayedBuffer {
            guard VTCreateCGImageFromCVPixelBuffer(displayedBuffer, options: nil, imageOut: &source) == noErr else { return nil }
        }
        guard let source else { return nil }
        let background = NSImage(cgImage: source, size: viewport.size)
        background.cacheMode = .never
        // Bake the current transform once, without the toast, cursor or screenshot controls.
        let scene = Scene(background: background, viewport: viewport)
        guard let bitmap = scene.render(bounds, density: density) else { return nil }
        let result = NSImage(size: viewport.size)
        result.addRepresentation(bitmap)
        result.cacheMode = .never
        return result
    }

    private func setContents(_ contents: Any?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.contents = contents
        CATransaction.commit()
    }

    private func applyViewport() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.frame = CGRect(
            x: viewport.offset.x,
            y: viewport.offset.y,
            width: viewport.size.width * viewport.scale,
            height: viewport.size.height * viewport.scale
        )
        CATransaction.commit()
    }
}

final class LiveZoomStreamOutput: NSObject, SCStreamOutput, SCStreamDelegate {
    private let lock = NSLock()
    private var pending: CVPixelBuffer?
    private var stopped = false
    private let onFrame: @MainActor (CVPixelBuffer) -> Void
    private let onError: @Sendable () -> Void

    init(onFrame: @escaping @MainActor (CVPixelBuffer) -> Void, onError: @escaping @Sendable () -> Void) {
        self.onFrame = onFrame
        self.onError = onError
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let statusRaw = attachments.first?[.status] as? Int,
              let status = SCFrameStatus(rawValue: statusRaw),
              status == .complete,
              let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        enqueue(pixelBuffer)
    }

    // One pending buffer doubles as the flag for an already scheduled main-thread update.
    func enqueue(_ buffer: CVPixelBuffer) {
        let schedule = lock.withLock {
            guard !stopped else { return false }
            let wasEmpty = pending == nil
            pending = buffer
            return wasEmpty
        }
        guard schedule else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let buffer = self.lock.withLock {
                defer { self.pending = nil }
                return self.pending
            }
            if let buffer { self.onFrame(buffer) }
        }
    }

    func stop() {
        lock.withLock {
            stopped = true
            pending = nil
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        onError()
    }
}

private final class ScrollTapContext {
    let scrollModifiers: UInt32
    weak var controller: LiveZoomController?
    var tap: CFMachPort?

    init(scrollModifiers: UInt32, controller: LiveZoomController) {
        self.scrollModifiers = scrollModifiers
        self.controller = controller
    }
}

private func carbonModifiers(from flags: CGEventFlags) -> UInt32 {
    var m: UInt32 = 0
    if flags.contains(.maskControl) { m |= UInt32(controlKey) }
    if flags.contains(.maskAlternate) { m |= UInt32(optionKey) }
    if flags.contains(.maskShift) { m |= UInt32(shiftKey) }
    if flags.contains(.maskCommand) { m |= UInt32(cmdKey) }
    return m
}

private func scrollTapCallback(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent, userInfo: UnsafeMutableRawPointer?) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let ctx = Unmanaged<ScrollTapContext>.fromOpaque(userInfo).takeUnretainedValue()
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let tap = ctx.tap { CGEvent.tapEnable(tap: tap, enable: true) }
        return Unmanaged.passUnretained(event)
    }
    guard type == .scrollWheel,
          carbonModifiers(from: event.flags) == ctx.scrollModifiers else {
        return Unmanaged.passUnretained(event)
    }
    guard event.getIntegerValueField(.scrollWheelEventMomentumPhase) == 0 else {
        return nil
    }
    let isContinuous = event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0
    let delta = isContinuous
        ? event.getDoubleValueField(.scrollWheelEventPointDeltaAxis1)
        : event.getDoubleValueField(.scrollWheelEventDeltaAxis1)
    let factor = exp(CGFloat(delta) * (isContinuous ? 0.007 : 0.14))
    if factor != 1 {
        MainActor.assumeIsolated {
            ctx.controller?.applyScrollZoom(factor: factor)
        }
    }
    return nil
}

@MainActor
final class LiveZoomController {
    static let escapeHotKeyID: UInt32 = 100

    private let screenFrame: CGRect
    private let displayID: CGDirectDisplayID?
    private let scaleFactor: CGFloat
    private let shortcutLabel: String
    private let scrollModifiers: UInt32
    private let window: NSWindow
    private let view: LiveZoomView
    private var stream: SCStream?
    private var output: LiveZoomStreamOutput?
    private let queue = DispatchQueue(label: "local.yong.ZoomPin.livezoom", qos: .userInteractive)
    private var timer: Timer?
    private var monitors = [Any]()
    private var escHotKey: EventHotKeyRef?
    private var tapSource: CFRunLoopSource?
    private var tapContext: ScrollTapContext?
    private var lastMouse: CGPoint
    private var stopped = false
    var onStop: (() -> Void)?

    init(screen: NSScreen, scale: CGFloat, initialImage: CGImage?, shortcutLabel: String, scrollModifiers: UInt32 = 0) {
        screenFrame = screen.frame
        displayID = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
        scaleFactor = screen.backingScaleFactor
        self.shortcutLabel = shortcutLabel
        self.scrollModifiers = scrollModifiers & Shortcut.validModifierMask
        let mouse = NSEvent.mouseLocation
        lastMouse = mouse
        let localPointer = CGPoint(x: mouse.x - screenFrame.minX, y: mouse.y - screenFrame.minY)
        let clampedScale = min(12, max(1, scale))
        view = LiveZoomView(size: screenFrame.size, scale: clampedScale, pointer: localPointer,
                            initialImage: initialImage, hint: Self.toastText(scale: clampedScale, scrollModifiers: self.scrollModifiers, shortcutLabel: shortcutLabel))

        let w = NSWindow(contentRect: screenFrame, styleMask: .borderless, backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.level = .screenSaver
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.ignoresMouseEvents = true
        w.contentView = view
        window = w
    }

    static func toastText(scale: CGFloat, scrollModifiers: UInt32, shortcutLabel: String) -> String {
        var parts = [String(format: "Live Zoom  %.1f×", scale)]
        if scrollModifiers != 0 {
            parts.append("\(Shortcut.modifierSymbols(scrollModifiers))+滚轮调倍率")
        }
        parts.append(shortcutLabel.isEmpty ? "Esc 退出" : "Esc 或 \(shortcutLabel) 退出")
        return parts.joined(separator: "   ·   ")
    }

    func start() {
        window.orderFrontRegardless()
        view.scheduleToastFade()
        installExitHandlers()
        installPointerTracking()
        installScrollZoom()
        Task { [weak self] in
            await self?.startStream()
        }
    }

    var currentScale: CGFloat { view.viewport.scale }

    func freezeForCapture() -> (screen: NSScreen, image: NSImage)? {
        guard !stopped, let screen = window.screen, let image = view.frozenImage(density: scaleFactor) else { return nil }
        return (screen, image)
    }

    // orderOut is asynchronous with respect to WindowServer. Never capture a still-visible overlay.
    struct Exit {
        let windowID: CGWindowID
        let streamStopped: Task<Void, Never>?

        @MainActor
        func waitForDesktop(isVisible: (CGWindowID) -> Bool = { id in
            let info = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]]
            return info?.first?[kCGWindowIsOnscreen as String] as? Bool == true
        }) async throws {
            await streamStopped?.value
            for _ in 0..<30 {
                if !isVisible(windowID) { return }
                try await Task.sleep(for: .milliseconds(10))
            }
            throw CocoaError(.fileReadUnknown)
        }
    }

    func stop() -> Exit? {
        guard !stopped else { return nil }
        stopped = true
        let id = CGWindowID(clamping: window.windowNumber)
        if let ref = escHotKey {
            UnregisterEventHotKey(ref)
            escHotKey = nil
        }
        if let ctx = tapContext, let tap = ctx.tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            if let source = tapSource {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
                tapSource = nil
            }
            CFMachPortInvalidate(tap)
            ctx.tap = nil
        }
        tapContext = nil
        timer?.invalidate()
        timer = nil
        for monitor in monitors { NSEvent.removeMonitor(monitor) }
        monitors.removeAll()
        output?.stop()
        window.orderOut(nil)
        view.updateFrame(nil)
        window.close()
        let activeStream = stream
        stream = nil
        output = nil
        let completion = activeStream.map { capture in
            Task<Void, Never> { try? await capture.stopCapture() }
        }
        return Exit(windowID: id, streamStopped: completion)
    }

    private func installExitHandlers() {
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(kVK_Escape), 0,
            EventHotKeyID(signature: 0x5A50494E, id: Self.escapeHotKeyID),
            GetApplicationEventTarget(), 0, &ref
        )
        if status == noErr { escHotKey = ref }

        if let localKey = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            if event.keyCode == 53 {
                self?.requestStop()
                return nil
            }
            return event
        }) {
            monitors.append(localKey)
        }
        if let globalKey = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            if event.keyCode == 53 {
                self?.requestStop()
            }
        }) {
            monitors.append(globalKey)
        }
    }

    private func installPointerTracking() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged, .otherMouseDragged]
        if let globalMove = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
            self?.syncPointer()
        }) {
            monitors.append(globalMove)
        }
        if let localMove = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] event in
            self?.syncPointer()
            return event
        }) {
            monitors.append(localMove)
        }
        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.syncPointer() }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func installScrollZoom() {
        guard scrollModifiers != 0 else { return }
        // Prefer an active CGEventTap when Accessibility permission is granted so modifier+scroll is swallowed cleanly.
        let ctx = ScrollTapContext(scrollModifiers: scrollModifiers, controller: self)
        let mask = CGEventMask(1 << CGEventType.scrollWheel.rawValue)
        if let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: scrollTapCallback,
            userInfo: Unmanaged.passUnretained(ctx).toOpaque()
        ) {
            ctx.tap = tap
            tapContext = ctx
            let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
            tapSource = source
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            return
        }

        // Fallback without Accessibility permission: observe global + local scrollWheel events.
        if let globalScroll = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel, handler: { [weak self] event in
            self?.handleScrollEvent(event)
        }) {
            monitors.append(globalScroll)
        }
        if let localScroll = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel, handler: { [weak self] event in
            if self?.handleScrollEvent(event) == true { return nil }
            return event
        }) {
            monitors.append(localScroll)
        }
    }

    @discardableResult
    private func handleScrollEvent(_ event: NSEvent) -> Bool {
        guard !stopped, scrollModifiers != 0,
              Shortcut.carbonModifiers(from: event.modifierFlags) == scrollModifiers else { return false }
        guard event.momentumPhase.isEmpty else { return true }
        let factor = exp(event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 0.007 : 0.14))
        if factor != 1 {
            applyScrollZoom(factor: factor)
        }
        return true
    }

    func applyScrollZoom(factor: CGFloat) {
        guard !stopped else { return }
        let mouse = NSEvent.mouseLocation
        lastMouse = mouse
        let local = CGPoint(x: mouse.x - screenFrame.minX, y: mouse.y - screenFrame.minY)
        let newScale = view.zoom(by: factor, at: local)
        view.showToast(
            Self.toastText(scale: newScale, scrollModifiers: scrollModifiers, shortcutLabel: shortcutLabel),
            duration: 1.2
        )
    }

    private func syncPointer() {
        guard !stopped else { return }
        let mouse = NSEvent.mouseLocation
        guard mouse != lastMouse else { return }
        lastMouse = mouse
        view.follow(CGPoint(x: mouse.x - screenFrame.minX, y: mouse.y - screenFrame.minY))
    }

    private func requestStop() {
        guard !stopped else { return }
        if let onStop { onStop() } else { _ = stop() }
    }

    // A newly ordered window can be absent from the first ScreenCaptureKit snapshot.
    // An empty exclusion list would feed the magnified output back into the next frame.
    enum Exclusion: Equatable {
        case window, application

        static func resolve(windowFound: Bool, applicationFound: Bool) -> Self? {
            if windowFound { return .window }
            return applicationFound ? .application : nil
        }
    }

    private func captureFilter() async throws -> SCContentFilter? {
        let pid = ProcessInfo.processInfo.processIdentifier
        for attempt in 0..<6 {
            if attempt > 0 { try await Task.sleep(for: .milliseconds(50)) }
            guard !stopped else { return nil }
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard !stopped, let display = content.displays.first(where: { $0.displayID == displayID }),
                  window.windowNumber > 0 else { return nil }
            let id = CGWindowID(window.windowNumber)
            let windows = content.windows.filter { $0.windowID == id }
            let apps = content.applications.filter { $0.processID == pid }
            switch Exclusion.resolve(windowFound: !windows.isEmpty, applicationFound: !apps.isEmpty) {
            case .window:
                return SCContentFilter(display: display, excludingWindows: windows)
            case .application:
                // Keep existing pins visible when only the process is listed.
                let others = content.windows.filter { $0.owningApplication?.processID == pid && $0.windowID != id }
                return SCContentFilter(display: display, excludingApplications: apps, exceptingWindows: others)
            case nil:
                continue
            }
        }
        return nil
    }

    private func startStream() async {
        do {
            guard let filter = try await captureFilter(), !stopped else {
                requestStop()
                return
            }

            let config = SCStreamConfiguration()
            config.width = Int(screenFrame.width * scaleFactor)
            config.height = Int(screenFrame.height * scaleFactor)
            config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
            config.queueDepth = 5
            config.showsCursor = false
            config.pixelFormat = kCVPixelFormatType_32BGRA

            let handler = LiveZoomStreamOutput(
                onFrame: { [weak self] buffer in
                    guard let self, !self.stopped else { return }
                    self.view.display(buffer)
                    self.syncPointer()
                },
                onError: { [weak self] in
                    DispatchQueue.main.async { self?.requestStop() }
                }
            )
            let captureStream = SCStream(filter: filter, configuration: config, delegate: handler)
            try captureStream.addStreamOutput(handler, type: .screen, sampleHandlerQueue: queue)
            guard !stopped else { return }
            stream = captureStream
            output = handler
            try await captureStream.startCapture()
            if stopped {
                try? await captureStream.stopCapture()
            }
        } catch {
            requestStop()
        }
    }
}
