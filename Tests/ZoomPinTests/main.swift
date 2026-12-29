import AppKit
import CoreVideo
import Combine

MainActor.assumeIsolated {
    _ = NSApplication.shared
    let size = CGSize(width:1000,height:600)
    var viewport = Viewport(size:size)
    let anchor = CGPoint(x:300,y:100)
    viewport.zoom(4,at:anchor)
    precondition(viewport.source(anchor) == anchor)
    viewport.move(to: CGPoint(x:100,y:-9999))
    precondition(viewport.offset == CGPoint(x:0,y:-1800))
    viewport.zoom(0.01,at:anchor)
    precondition(viewport.scale == 1 && viewport.offset == .zero)
    let image = NSImage(size:size, flipped:false) { rect in
        NSColor.blue.setFill()
        rect.fill()
        NSColor.red.setFill()
        CGRect(x:0,y:0,width:1000,height:200).fill()
        return true
    }
    var scene = Scene(background:image,viewport:viewport)
    scene.marks = [Mark(tool:.pen,color:.green,width:4,points:[CGPoint(x:280,y:100),CGPoint(x:320,y:100)])]
    scene.viewport.zoom(2,at:anchor)
    let rep = scene.render(CGRect(x:250,y:50,width:100,height:300),density:2)!
    precondition(rep.pixelsWide == 200 && rep.pixelsHigh == 600)
    precondition(rep.colorAt(x:100,y:499)!.greenComponent > 0.9)
    precondition(rep.colorAt(x:100,y:20)!.blueComponent > 0.9)
    precondition(rep.colorAt(x:100,y:580)!.redComponent > 0.9)
    // An unannotated, resized pin exports its original pixels without a second render.
    do {
        let source = NSImage(size: rep.size)
        source.addRepresentation(rep)
        source.cacheMode = .never
        let plain = PinView(image: source)
        plain.setFrameSize(CGSize(width: 74, height: 174))
        var exports = 0
        plain.exportImage = { _, bitmap in
            precondition(bitmap === rep && bitmap.pixelsWide == 200 && bitmap.pixelsHigh == 600)
            exports += 1
        }
        _ = plain.perform(NSSelectorFromString("copyPin"))
        _ = plain.perform(NSSelectorFromString("savePin"))
        precondition(exports == 2)
    }
    let pin = PinView(image: image)
    precondition(pin.frame.size == CGSize(width: 1024, height: 624))
    for factor in [0.25, 1.0, 1.5] {
        let frame = PinView.frameAround(CGRect(x: 0, y: 0, width: 1000*factor, height: 600*factor))
        pin.setFrameSize(frame.size)
        let bitmap = pin.bitmapImageRepForCachingDisplay(in: pin.bounds)!
        pin.cacheDisplay(in: pin.bounds, to: bitmap)
        let density = bitmap.pixelsWide / Int(frame.width)
        for x in [0, bitmap.pixelsWide - 1] {
            let step = x == 0 ? density : -density
            let y = bitmap.pixelsHigh / 2
            let outer = bitmap.colorAt(x:x,y:y)!.alphaComponent
            let shade = bitmap.colorAt(x:x+9*step,y:y)!.alphaComponent
            let edge = bitmap.colorAt(x:x+11*step,y:y)!.alphaComponent
            precondition(outer < 0.01 && shade > outer && shade < 0.2)
            precondition(edge > shade && edge < 0.55)
            precondition(bitmap.colorAt(x:x+12*step,y:y)!.blueComponent > 0.9)
        }
        if factor == 0.25 && CommandLine.arguments.contains("--pin-preview") {
            let preview = NSImage(size: CGSize(width: 600, height: 200))
            preview.lockFocus()
            for (x,white) in [(0.0,0.97),(300.0,0.13)] {
                NSColor(white:white,alpha:1).setFill()
                CGRect(x:x,y:0,width:300,height:200).fill()
                bitmap.draw(in:CGRect(x:x+13,y:13,width:274,height:174), from:.zero, operation:.sourceOver, fraction:1, respectFlipped:false, hints:nil)
            }
            preview.unlockFocus()
            let output = NSBitmapImageRep(data:preview.tiffRepresentation!)!
            try! output.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/pin-preview.png"))
        }
    }
    precondition(image.size == size)
    let pinWindow = NSWindow(contentRect: CGRect(x:100,y:180,width:524,height:324),
                             styleMask:.borderless,backing:.buffered,defer:false)
    pinWindow.isReleasedWhenClosed = false
    pinWindow.contentView = pin
    func pinEvent(_ type: NSEvent.EventType, _ x: CGFloat = 50, _ y: CGFloat = 60) -> NSEvent {
        NSEvent.mouseEvent(with:type,location:CGPoint(x:x,y:y),modifierFlags:[],timestamp:0,
                           windowNumber:pinWindow.windowNumber,context:nil,eventNumber:0,
                           clickCount:1,pressure:1)!
    }
    let origin = pinWindow.frame.origin
    precondition(pin.pinCursor == NSCursor.openHand)
    pin.mouseDown(with:pinEvent(.leftMouseDown))
    precondition(pin.pinCursor == NSCursor.closedHand)
    pin.mouseDragged(with:pinEvent(.leftMouseDragged,70,90))
    pin.mouseUp(with:pinEvent(.leftMouseUp))
    precondition(pin.pinCursor == NSCursor.openHand)
    precondition(pinWindow.frame.origin == CGPoint(x:origin.x+20,y:origin.y+30))
    pin.rightMouseDown(with:pinEvent(.rightMouseDown))
    let pinPanel = pinWindow.childWindows!.first!
    let controls = (pinPanel.contentView!.subviews.first as! NSStackView).arrangedSubviews.compactMap { $0 as? NSButton }
    precondition(controls.count == 13 && controls.allSatisfy { $0.image != nil })
    controls[1].performClick(nil)
    precondition(pin.pinCursor == NSCursor.crosshair)
    controls[7].performClick(nil)
    precondition(pin.palette.isShown && pin.palette.choices.count == 5)
    pin.palette.choices[3].performClick(nil)
    precondition(!pin.palette.isShown && pin.palette.index == 3 && controls[7].contentTintColor == Preferences.colors[3])
    pin.mouseDown(with:pinEvent(.leftMouseDown,62,62))
    pin.mouseDragged(with:pinEvent(.leftMouseDragged,162,62))
    pin.mouseUp(with:pinEvent(.leftMouseUp,162,62))
    var result: NSBitmapImageRep?
    pin.exportImage = { action, bitmap in
        precondition(action == .copy)
        result = bitmap
    }
    controls[10].performClick(nil)
    precondition(result?.size == size && result!.colorAt(x:200,y:500)!.greenComponent > 0.5)
    pin.rightMouseDown(with:pinEvent(.rightMouseDown))
    precondition(pinWindow.childWindows?.isEmpty ?? true)
    precondition(pin.pinCursor == NSCursor.openHand)
    pin.rightMouseDown(with:pinEvent(.rightMouseDown))
    let reopened = pinWindow.childWindows!.first!
    let actions = (reopened.contentView!.subviews.first as! NSStackView).arrangedSubviews as! [NSButton]
    actions[8].performClick(nil)
    actions[10].performClick(nil)
    precondition(result!.colorAt(x:200,y:500)!.redComponent > 0.9)
    actions[9].performClick(nil)
    precondition(pin.frame.size == CGSize(width:1024,height:624))
    actions[12].performClick(nil)
    precondition(pinWindow.childWindows?.isEmpty ?? true)
    print("Pin cursor, dragging, toolbar, ink, export and close passed")
    do {
        let canvas = Canvas(size:size, mode:.capture, image:image, pointer:anchor)
        let window = NSWindow(contentRect:CGRect(origin:.zero,size:size),styleMask:.borderless,backing:.buffered,defer:false)
        window.contentView = canvas
        func key(_ text: String, code: UInt16) -> NSEvent {
            NSEvent.keyEvent(with:.keyDown, location:.zero, modifierFlags:[], timestamp:0,
                             windowNumber:window.windowNumber, context:nil, characters:text,
                             charactersIgnoringModifiers:text, isARepeat:false, keyCode:code)!
        }
        precondition(canvas.subviews.isEmpty)
        canvas.keyDown(with:key("3",code:20))
        let bar = canvas.subviews.first!
        precondition(bar.isHidden)
        canvas.keyDown(with:key(" ",code:49))
        precondition(canvas.subviews.first === bar && !bar.isHidden)
        let stack = bar.subviews.first as! NSStackView
        precondition((stack.arrangedSubviews[3] as! ToolButton).toolSelected)
        precondition(canvas.subviews.filter { $0 is NSVisualEffectView }.count == 1)
    }
    for mode in Mode.allCases {
        let w = NSWindow(contentRect:CGRect(origin:.zero,size:size),styleMask:.borderless,backing:.buffered,defer:false)
        let canvas = Canvas(size:size,mode:mode,image:mode == .draw ? nil : image,pointer:anchor)
        w.contentView = canvas
        canvas.layoutSubtreeIfNeeded()
        if mode == .capture { precondition(canvas.subviews.isEmpty) }
        else { precondition(canvas.subviews.first is NSVisualEffectView) }
        if mode == .capture {
            func event(_ type: NSEvent.EventType,_ x:CGFloat,_ y:CGFloat) -> NSEvent {
                NSEvent.mouseEvent(with:type,location:CGPoint(x:x,y:y),modifierFlags:[],timestamp:0,windowNumber:w.windowNumber,context:nil,eventNumber:0,clickCount:1,pressure:1)!
            }
            canvas.mouseDown(with:event(.leftMouseDown,400,350))
            canvas.mouseDragged(with:event(.leftMouseDragged,120,100))
            canvas.mouseUp(with:event(.leftMouseUp,120,100))
            let bar = canvas.subviews.first!
            precondition(!bar.isHidden)
            canvas.layoutSubtreeIfNeeded()
            let toolbar = bar.subviews.first as! NSStackView
            let icons = toolbar.arrangedSubviews.compactMap { $0 as? ToolButton }
            let label = canvas.subviews.last as! NSTextField
            precondition(icons.count == 14)
            w.level = .screenSaver
            w.orderFrontRegardless()
            icons[7].performClick(nil)
            precondition(canvas.palette.isShown && canvas.palette.choices.count == 5)
            precondition(canvas.palette.choices[0].window!.level.rawValue >= w.level.rawValue)
            canvas.palette.choices[2].performClick(nil)
            precondition(!canvas.palette.isShown && canvas.palette.index == 2)
            w.orderOut(nil)
            var hints = Set<String>()
            for icon in icons {
                icon.hover?(icon,true)
                precondition(!label.isHidden && !label.stringValue.isEmpty)
                precondition(canvas.bounds.contains(label.frame) && !bar.frame.intersects(label.frame))
                hints.insert(label.stringValue)
                icon.hover?(icon,false)
                precondition(label.isHidden)
            }
            precondition(hints.count == icons.count)
            icons[10].hover?(icons[10],true)
            precondition(label.stringValue.contains("贴到屏幕"))
            var copied = false
            canvas.finish = { action, bitmap, _ in
                copied = action == .copy && bitmap?.size == CGSize(width:280,height:250)
            }
            canvas.keyDown(with:NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:w.windowNumber,context:nil,characters:"\r",charactersIgnoringModifiers:"\r",isARepeat:false,keyCode:36)!)
            precondition(copied)
            icons[10].hover?(icons[10],false)
            canvas.mouseDown(with:event(.leftMouseDown,140,120))
            canvas.mouseDragged(with:event(.leftMouseDragged,240,120))
            canvas.mouseUp(with:event(.leftMouseUp,240,120))
            let handle = canvas.resizeHandle!
            precondition(handle.contains(CGPoint(x:400,y:350)) && handle.width == 28)
            precondition(icons[7].image?.size == CGSize(width:15,height:15))
            if CommandLine.arguments.contains("--resize-preview") {
                let region = CGRect(x: 0,y: 0,width: 540,height: 420)
                let bitmap = canvas.bitmapImageRepForCachingDisplay(in: region)!
                canvas.cacheDisplay(in: region, to: bitmap)
                try! bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:".build/resize-preview.png"))
            }
            var destinations: [CGRect] = []
            canvas.finish = { action, bitmap, screenRect in
                precondition(action == .pin && bitmap?.size == CGSize(width:280,height:250))
                let d = bitmap!.pixelsWide / 280
                precondition(bitmap!.colorAt(x:50*d, y:230*d)!.blueComponent > 0.6)
                destinations.append(w.convertFromScreen(screenRect))
            }
            let x = handle.midX, y = handle.midY
            canvas.mouseDown(with:event(.leftMouseDown,x,y))
            canvas.mouseUp(with:event(.leftMouseUp,x,y))
            precondition(destinations.isEmpty)
            canvas.mouseDown(with:event(.leftMouseDown,x,y))
            canvas.mouseDragged(with:event(.leftMouseDragged,x+140,y+125))
            precondition(destinations.isEmpty && bar.isHidden)
            canvas.mouseUp(with:event(.leftMouseUp,x+140,y+125))
            precondition(destinations == [CGRect(x:120,y:100,width:420,height:375)])
            let center = CGPoint(x:260,y:225)
            canvas.scaleSelection(by:0.5,at:center,phase:.began)
            canvas.scaleSelection(by:1,at:center,phase:.cancelled)
            precondition(destinations.count == 1 && !bar.isHidden)
            canvas.scaleSelection(by:0.5,at:center,phase:.began)
            canvas.scaleSelection(by:1,at:center,phase:.ended)
            precondition(destinations.last == CGRect(x:190,y:162.5,width:140,height:125))
            canvas.scaleSelection(by:2,at:center,phase:[])
            precondition(destinations.count == 3 && destinations.last?.width == 560)
            icons[0].performClick(nil)
            canvas.mouseDown(with:event(.leftMouseDown,200,200))
            canvas.mouseDragged(with:event(.leftMouseDragged,260,240))
            canvas.mouseUp(with:event(.leftMouseUp,260,240))
            precondition(canvas.resizeHandle!.contains(CGPoint(x:460,y:390)))
            icons[10].performClick(nil)
            precondition(destinations.last == CGRect(x:180,y:140,width:280,height:250))
            print("Selection drag, cancellation, pinch, wheel and native-resolution ink passed")
        }
        let visibleBar = canvas.subviews.first!
        precondition(visibleBar.frame.width > 300 && visibleBar.frame.width < size.width && visibleBar.frame.height >= 44)
    }
    do {
        // Window coordinate conversion, filtering, multi-monitor clipping and pin margin inset.
        let entries = [
            ScreenWindows.Entry(number: 1, bounds: CGRect(x: 0, y: 0, width: 1470, height: 33), layer: 24, alpha: 1, ownerName: "Window Server", isOnscreen: true),
            ScreenWindows.Entry(number: 2, bounds: CGRect(x: 200, y: 100, width: 500, height: 400), layer: 0, alpha: 1, ownerName: "Safari", isOnscreen: true),
            ScreenWindows.Entry(number: 3, bounds: CGRect(x: 50, y: 50, width: 200, height: 150), layer: 3, alpha: 1, ownerName: "ZoomPin", isOnscreen: true),
            ScreenWindows.Entry(number: 4, bounds: CGRect(x: 0, y: 0, width: 10, height: 10), layer: 0, alpha: 1, ownerName: "Helper", isOnscreen: true),
            ScreenWindows.Entry(number: 5, bounds: CGRect(x: 100, y: 100, width: 300, height: 300), layer: 0, alpha: 0, ownerName: "Hidden", isOnscreen: true),
            ScreenWindows.Entry(number: 6, bounds: CGRect(x: 100, y: 100, width: 300, height: 300), layer: -10, alpha: 1, ownerName: "Desktop", isOnscreen: true),
            ScreenWindows.Entry(number: 7, bounds: CGRect(x: 100, y: 100, width: 300, height: 300), layer: 0, alpha: 1, ownerName: "Dock", isOnscreen: true),
            ScreenWindows.Entry(number: 8, bounds: CGRect(x: -400, y: -100, width: 500, height: 400), layer: 0, alpha: 1, ownerName: "Secondary", isOnscreen: true)
        ]
        let primaryRects = ScreenWindows.rects(
            on: CGRect(x: 0, y: 0, width: 1470, height: 956),
            primaryHeight: 956,
            pinWindowNumbers: [3],
            entries: entries
        )
        // Safari: y = 956 - (100 + 400) = 456
        // Pin #3: y = 956 - (50 + 150) = 756, inset by 12 -> (62, 768, 176, 126)
        // Secondary clipped to primary x in [0, 100], y = 956 - (-100 + 400) = 656, height 400 clipped to 956 -> (0, 656, 100, 300)
        precondition(primaryRects == [
            CGRect(x: 200, y: 456, width: 500, height: 400),
            CGRect(x: 62, y: 768, width: 176, height: 126),
            CGRect(x: 0, y: 656, width: 100, height: 300)
        ])
        let secondaryRects = ScreenWindows.rects(
            on: CGRect(x: -1920, y: 0, width: 1920, height: 1080),
            primaryHeight: 956,
            entries: entries
        )
        // Secondary on left screen (-1920, 0, 1920, 1080): x = -400 - (-1920) = 1520, y = 956 - 300 - 0 = 656, width clipped to 400
        precondition(secondaryRects == [CGRect(x: 1520, y: 656, width: 400, height: 400)])

        // Canvas hover snapping, click-to-select, direct export, drag override and re-select.
        let front = CGRect(x: 320, y: 180, width: 380, height: 260)
        let back = CGRect(x: 120, y: 100, width: 460, height: 320)
        let w = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
        let snapCanvas = Canvas(size: size, mode: .capture, image: image, pointer: CGPoint(x: 400, y: 260), windows: [front, back])
        w.contentView = snapCanvas
        snapCanvas.layoutSubtreeIfNeeded()
        precondition(snapCanvas.subviews.isEmpty)
        func event(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) -> NSEvent {
            NSEvent.mouseEvent(with: type, location: CGPoint(x: x, y: y), modifierFlags: [], timestamp: 0,
                               windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        }
        // Initial pointer hits front window; toolbar remains hidden until confirmed.
        precondition(snapCanvas.snappedWindow == front && snapCanvas.selection == nil && snapCanvas.subviews.isEmpty)
        // Moving to exposed region of back window updates snap target; empty area clears it.
        snapCanvas.mouseMoved(with: event(.mouseMoved, 180, 160))
        precondition(snapCanvas.snappedWindow == back)
        snapCanvas.mouseMoved(with: event(.mouseMoved, 20, 20))
        precondition(snapCanvas.snappedWindow == nil)
        // Hover front window and press Return to copy directly without clicking first.
        snapCanvas.mouseMoved(with: event(.mouseMoved, 450, 260))
        precondition(snapCanvas.snappedWindow == front)
        var directCopied: CGSize?
        snapCanvas.finish = { action, bitmap, _ in
            if action == .copy { directCopied = bitmap?.size }
        }
        snapCanvas.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                                  windowNumber: w.windowNumber, context: nil, characters: "\r",
                                                  charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: 36)!)
        precondition(directCopied == front.size && snapCanvas.subviews.isEmpty)
        // Click with slight jitter (< 3pt) confirms the snapped window and shows toolbar + handle.
        snapCanvas.mouseDown(with: event(.leftMouseDown, 450, 260))
        snapCanvas.mouseDragged(with: event(.leftMouseDragged, 451, 261))
        snapCanvas.mouseUp(with: event(.leftMouseUp, 451, 261))
        let bar = snapCanvas.subviews.first!
        precondition(snapCanvas.selection == front && snapCanvas.snappedWindow == nil && !bar.isHidden)
        precondition(snapCanvas.resizeHandle!.contains(CGPoint(x: front.maxX, y: front.maxY)))
        // Click outside active selection without dragging returns to hover-snap mode.
        snapCanvas.mouseDown(with: event(.leftMouseDown, 180, 160))
        snapCanvas.mouseUp(with: event(.leftMouseUp, 180, 160))
        precondition(snapCanvas.selection == nil && snapCanvas.snappedWindow == back && bar.isHidden)
        // Dragging >= 3pt starting inside a hovered window switches to custom freeform box selection.
        snapCanvas.mouseDown(with: event(.leftMouseDown, 200, 200))
        snapCanvas.mouseDragged(with: event(.leftMouseDragged, 350, 320))
        snapCanvas.mouseUp(with: event(.leftMouseUp, 350, 320))
        precondition(snapCanvas.selection == CGRect(x: 200, y: 200, width: 150, height: 120) && !bar.isHidden)
        // Return to hover mode and press Space to select full screen.
        snapCanvas.mouseDown(with: event(.leftMouseDown, 20, 20))
        snapCanvas.mouseUp(with: event(.leftMouseUp, 20, 20))
        precondition(snapCanvas.selection == nil)
        snapCanvas.mouseMoved(with: event(.mouseMoved, 450, 260))
        precondition(snapCanvas.snappedWindow == front)
        snapCanvas.keyDown(with: NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                                  windowNumber: w.windowNumber, context: nil, characters: " ",
                                                  charactersIgnoringModifiers: " ", isARepeat: false, keyCode: 49)!)
        precondition(snapCanvas.selection == CGRect(origin: .zero, size: size) && snapCanvas.snappedWindow == nil && !bar.isHidden)
        print("Window snapping coordinate, hover, click, drag override and full-screen checks passed")
    }
    do {
        // Viewport.follow keeps the pixel under the cursor 1:1 aligned across the entire display.
        var vp = Viewport(size: size)
        vp.zoom(2.5, at: anchor)
        for p in [CGPoint(x: 0, y: 0), CGPoint(x: 250, y: 150), CGPoint(x: 1000, y: 600)] {
            vp.follow(p)
            let mapped = vp.source(p)
            precondition(abs(mapped.x - p.x) < 0.001 && abs(mapped.y - p.y) < 0.001)
        }
        vp.follow(CGPoint(x: 1400, y: -200))
        precondition(vp.offset == CGPoint(x: -1500, y: 0))

        // A stalled main thread should see only the newest frame. Stop discards pending and late frames.
        func frame(_ width: Int) -> CVPixelBuffer {
            var pixelBuffer: CVPixelBuffer?
            let status = CVPixelBufferCreate(nil, width, 8, kCVPixelFormatType_32BGRA, nil, &pixelBuffer)
            precondition(status == kCVReturnSuccess)
            return pixelBuffer!
        }
        var widths = [Int]()
        let output = LiveZoomStreamOutput(onFrame: { widths.append(CVPixelBufferGetWidth($0)) }, onError: {})
        for width in 8...64 { output.enqueue(frame(width)) }
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        precondition(widths == [64])
        output.enqueue(frame(32))
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        output.enqueue(frame(16))
        output.stop()
        output.enqueue(frame(8))
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        precondition(widths == [64, 32])

        // A mode switch must wait for both the stream and the compositor, even after Esc.
        var stoppedStream = false
        var desktopReady = false
        var checks = 0
        let shutdown = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(10))
            stoppedStream = true
        }
        let exit = LiveZoomController.Exit(windowID: 42, streamStopped: shutdown)
        Task { @MainActor in
            try! await exit.waitForDesktop { id in
                precondition(stoppedStream && id == 42)
                checks += 1
                return checks < 3
            }
            desktopReady = true
        }
        let deadline = Date().addingTimeInterval(1)
        while !desktopReady && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
        precondition(desktopReady && checks == 3)

        // Never start an unfiltered stream, even when the menu-bar app has no other windows.
        typealias Exclusion = LiveZoomController.Exclusion
        precondition(Exclusion.resolve(windowFound: false, applicationFound: false) == nil)
        precondition(Exclusion.resolve(windowFound: false, applicationFound: true) == .application)
        precondition(Exclusion.resolve(windowFound: true, applicationFound: true) == .window)
        precondition(Exclusion.resolve(windowFound: true, applicationFound: false) == .window)

        // A 2x backing bitmap must still occupy 1.5x the logical display before and after frame delivery.
        let retina = scene.render(CGRect(origin: .zero, size: size), density: 2)!.cgImage!
        let direct = LiveZoomView(size: size, scale: 1.5, pointer: anchor, initialImage: retina, hint: "")
        let expected = CGRect(x: -anchor.x / 2, y: -anchor.y / 2, width: size.width * 1.5, height: size.height * 1.5)
        precondition(retina.width == Int(size.width * 2) && direct.contentFrame == expected)
        for _ in 0..<10 { direct.updateFrame(retina) }
        precondition(direct.contentFrame == expected && direct.viewport.scale == 1.5)

        // Freeze the actual IOSurface at the last pointer position, not the underlying desktop.
        do {
            let view = LiveZoomView(size: CGSize(width: 100, height: 60), scale: 2,
                                    pointer: CGPoint(x: 25, y: 30), initialImage: retina, hint: "Live Zoom")
            precondition(view.frozenImage(density: 2) != nil)
            var buffer: CVPixelBuffer?
            let attrs = [kCVPixelBufferIOSurfacePropertiesKey: [:] as NSDictionary] as CFDictionary
            precondition(CVPixelBufferCreate(nil, 200, 120, kCVPixelFormatType_32BGRA, attrs, &buffer) == kCVReturnSuccess)
            let pixels = buffer!
            CVPixelBufferLockBaseAddress(pixels, [])
            for y in 0..<120 {
                let row = CVPixelBufferGetBaseAddress(pixels)!.advanced(by: y * CVPixelBufferGetBytesPerRow(pixels))
                    .assumingMemoryBound(to: UInt32.self)
                for x in 0..<200 { row[x] = y < 60 ? (x < 100 ? 0xffff0000 : 0xff00ff00) : 0xff0000ff }
            }
            CVPixelBufferUnlockBaseAddress(pixels, [])
            view.display(pixels)
            let frozen = view.frozenImage(density: 2)!
            let bitmap = frozen.representations.first as! NSBitmapImageRep
            // Frozen Live Zoom captures allow free selection only, with no hover or click snapping.
            let canvas = Canvas(size: frozen.size, mode: .capture, image: frozen, pointer: .zero, windows: [])
            func mouse(_ type: NSEvent.EventType, _ x: CGFloat, _ y: CGFloat) -> NSEvent {
                NSEvent.mouseEvent(with: type, location: CGPoint(x: x, y: y), modifierFlags: [], timestamp: 0,
                                   windowNumber: 0, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            }
            canvas.mouseMoved(with: mouse(.mouseMoved, 40, 40))
            precondition(canvas.snappedWindow == nil)
            canvas.mouseDown(with: mouse(.leftMouseDown, 40, 40))
            canvas.mouseUp(with: mouse(.leftMouseUp, 40, 40))
            precondition(canvas.selection == nil)
            canvas.mouseDown(with: mouse(.leftMouseDown, 0, 30))
            canvas.mouseDragged(with: mouse(.leftMouseDragged, 75, 60))
            canvas.mouseUp(with: mouse(.leftMouseUp, 75, 60))
            precondition(canvas.selection == CGRect(x: 0, y: 30, width: 75, height: 30))
            view.follow(CGPoint(x: 99, y: 59))
            view.updateFrame(nil)
            precondition(bitmap.pixelsWide == 200 && bitmap.pixelsHigh == 120)
            precondition(bitmap.colorAt(x: 130, y: 20)!.redComponent > 0.9)
            precondition(bitmap.colorAt(x: 170, y: 20)!.greenComponent > 0.9)
            precondition(bitmap.colorAt(x: 70, y: 100)!.blueComponent > 0.9)
            let crop = Scene(background: frozen, viewport: Viewport(size: frozen.size)).render(canvas.selection!, density: 2)!
            precondition(crop.pixelsWide == 150 && crop.pixelsHigh == 60 && crop.colorAt(x: 130, y: 20)!.redComponent > 0.9)
        }

        // LiveZoomView respects configured initial scale (including < 2.0x), follows pointer, and zooms dynamically around cursor.
        let liveView = LiveZoomView(size: size, scale: 1.5, pointer: CGPoint(x: 300, y: 200), initialImage: nil, hint: "Live Zoom 1.5×")
        precondition(liveView.viewport.scale == 1.5)
        precondition(liveView.contentFrame == CGRect(x: -150, y: -100, width: 1500, height: 900))
        liveView.follow(CGPoint(x: 600, y: 400))
        precondition(liveView.contentFrame == CGRect(x: -300, y: -200, width: 1500, height: 900))
        let zoomedScale = liveView.zoom(by: 2.0, at: CGPoint(x: 400, y: 250))
        precondition(abs(zoomedScale - 3.0) < 0.001)
        let locked = liveView.viewport.source(CGPoint(x: 400, y: 250))
        precondition(abs(locked.x - 400) < 0.001 && abs(locked.y - 250) < 0.001)
        precondition(liveView.zoom(by: 0.1, at: CGPoint(x: 400, y: 250)) == 1.0)
        precondition(liveView.zoom(by: 20.0, at: CGPoint(x: 400, y: 250)) == 12.0)

        // Closing the overlay releases both references even while the export handler is on the stack.
        var frozen: NSImage? = NSImage(size: size)
        weak var original: NSImage?
        original = frozen
        let closing = Canvas(size: size, mode: .zoom, image: frozen, pointer: anchor)
        closing.startLiveZoom = { [frozen] _ in _ = frozen?.size }
        frozen = nil
        precondition(original != nil)
        closing.discardCapture()
        precondition(original == nil && closing.startLiveZoom == nil)

        // Freeze Zoom right-click toggles toolbar instead of exiting; Live Zoom button fires callback with current scale.
        var zoomPrefs = Preferences()
        zoomPrefs.zoom = 3.5
        let zw = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
        let zoomCanvas = Canvas(size: size, mode: .zoom, image: image, pointer: anchor, preferences: zoomPrefs)
        zw.contentView = zoomCanvas
        zoomCanvas.layoutSubtreeIfNeeded()
        let zBar = zoomCanvas.subviews.first!
        var exited = false
        var liveScale: CGFloat?
        zoomCanvas.finish = { _, _, _ in exited = true }
        zoomCanvas.startLiveZoom = { liveScale = $0 }
        let rightClick = NSEvent.mouseEvent(with: .rightMouseDown, location: anchor, modifierFlags: [], timestamp: 0,
                                            windowNumber: zw.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        precondition(!zBar.isHidden)
        zoomCanvas.rightMouseDown(with: rightClick)
        precondition(zBar.isHidden && !exited)
        zoomCanvas.rightMouseDown(with: rightClick)
        precondition(!zBar.isHidden && !exited)
        let zStack = zBar.subviews.first as! NSStackView
        let liveButton = zStack.arrangedSubviews[1] as! ToolButton
        liveButton.performClick(nil)
        precondition(liveScale == 3.5 && !exited)

        // Capture mode right-click still exits.
        let cw = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
        let capCanvas = Canvas(size: size, mode: .capture, image: image, pointer: anchor)
        cw.contentView = capCanvas
        var capExited = false
        capCanvas.finish = { _, _, _ in capExited = true }
        capCanvas.rightMouseDown(with: rightClick)
        precondition(capExited)
        print("Freeze Zoom right-click toggle and Live Zoom checks passed")
    }
    do {
        // StrokeTool popover for Pen & Arrow: opens BELOW toolbar when space allows, independent width/style, toggle, switch, and dashed/dotted pixel rendering.
        let sw = NSWindow(contentRect: CGRect(x: 100, y: 200, width: size.width, height: size.height), styleMask: .borderless, backing: .buffered, defer: false)
        let strokeCanvas = Canvas(size: size, mode: .zoom, image: image, pointer: anchor)
        sw.contentView = strokeCanvas
        strokeCanvas.layoutSubtreeIfNeeded()
        sw.level = .screenSaver
        sw.orderFrontRegardless()
        defer { sw.orderOut(nil) }
        let sBar = strokeCanvas.subviews.first!
        let sStack = sBar.subviews.first as! NSStackView
        let penBtn = sStack.arrangedSubviews[2] as! ToolButton
        let arrowBtn = sStack.arrangedSubviews[3] as! ToolButton
        let boxBtn = sStack.arrangedSubviews[4] as! ToolButton

        // Click pen -> opens popover BELOW button and above screenSaver level with 3 line styles.
        penBtn.performClick(nil)
        precondition(strokeCanvas.strokeTool.isShown && strokeCanvas.strokeTool.currentTool == .pen)
        precondition(strokeCanvas.strokeTool.styleChoices.count == 3)
        let popWindow = strokeCanvas.strokeTool.styleChoices[0].window!
        let penScreenRect = sw.convertToScreen(penBtn.convert(penBtn.bounds, to: nil))
        precondition(popWindow.level.rawValue >= sw.level.rawValue)
        precondition(popWindow.frame.maxY <= penScreenRect.minY + 4)
        let penSlider = strokeCanvas.strokeTool.widthSlider!
        penSlider.doubleValue = 8
        penSlider.sendAction(penSlider.action, to: penSlider.target)
        strokeCanvas.strokeTool.styleChoices[2].performClick(nil) // dotted
        precondition(strokeCanvas.strokeTool.width(for: .pen) == 8 && strokeCanvas.strokeTool.style(for: .pen) == .dotted)

        // Click arrow while pen popover is open -> moves popover to arrow with independent defaults.
        arrowBtn.performClick(nil)
        precondition(strokeCanvas.strokeTool.isShown && strokeCanvas.strokeTool.currentTool == .arrow)
        precondition(strokeCanvas.strokeTool.width(for: .arrow) == 3 && strokeCanvas.strokeTool.style(for: .arrow) == .solid)
        let arrowSlider = strokeCanvas.strokeTool.widthSlider!
        arrowSlider.doubleValue = 6
        arrowSlider.sendAction(arrowSlider.action, to: arrowSlider.target)
        strokeCanvas.strokeTool.styleChoices[1].performClick(nil) // dashed
        precondition(strokeCanvas.strokeTool.width(for: .arrow) == 6 && strokeCanvas.strokeTool.style(for: .arrow) == .dashed)
        precondition(strokeCanvas.strokeTool.width(for: .pen) == 8 && strokeCanvas.strokeTool.style(for: .pen) == .dotted)

        // Clicking arrow again toggles popover closed; clicking box keeps it closed.
        arrowBtn.performClick(nil)
        precondition(!strokeCanvas.strokeTool.isShown)
        arrowBtn.performClick(nil)
        precondition(strokeCanvas.strokeTool.isShown)
        boxBtn.performClick(nil)
        precondition(!strokeCanvas.strokeTool.isShown)

        // Pressing 1 -> 2 -> 3 -> 6 -> 4 via keyboard works even while popovers hold key focus.
        func keyEvent(_ win: NSWindow, _ ch: String, _ code: UInt16) -> NSEvent {
            NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                             windowNumber: win.windowNumber, context: nil, characters: ch,
                             charactersIgnoringModifiers: ch, isARepeat: false, keyCode: code)!
        }
        strokeCanvas.keyDown(with: keyEvent(sw, "1", 18))
        precondition(strokeCanvas.strokeTool.isShown && strokeCanvas.strokeTool.currentTool == .pen)
        let penPopWin = strokeCanvas.strokeTool.styleChoices[0].window!
        penPopWin.sendEvent(keyEvent(penPopWin, "2", 19))
        precondition(strokeCanvas.strokeTool.isShown && strokeCanvas.strokeTool.currentTool == .arrow)
        let arrowPopWin = strokeCanvas.strokeTool.styleChoices[0].window!
        arrowPopWin.sendEvent(keyEvent(arrowPopWin, "3", 20))
        precondition(!strokeCanvas.strokeTool.isShown && boxBtn.toolSelected)
        strokeCanvas.keyDown(with: keyEvent(sw, "6", 22))
        precondition(strokeCanvas.textTool.isShown)
        let textPopWin = strokeCanvas.textTool.popoverWindow!
        textPopWin.sendEvent(keyEvent(textPopWin, "4", 21))
        precondition(!strokeCanvas.textTool.isShown && (sStack.arrangedSubviews[5] as! ToolButton).toolSelected)

        // Render dashed arrow and dotted pen onto a solid blue background and verify real dash/dot gaps exist.
        var styleScene = Scene(background: image, viewport: Viewport(size: size))
        styleScene.marks = [
            Mark(tool: .pen, color: .white, width: 6, points: [CGPoint(x: 100, y: 400), CGPoint(x: 500, y: 400)], style: .dotted),
            Mark(tool: .arrow, color: .white, width: 6, points: [CGPoint(x: 100, y: 300), CGPoint(x: 500, y: 300)], style: .dashed)
        ]
        let rendered = styleScene.render(CGRect(origin: .zero, size: size), density: 1)!
        // Scan along y = 600 - 400 = 200 (dotted pen) and y = 600 - 300 = 300 (dashed arrow): both must have white AND blue gaps!
        for scanY in [200, 300] {
            var whitePixels = 0, bluePixels = 0
            for x in 120..<460 {
                let c = rendered.colorAt(x: x, y: scanY)!
                if c.redComponent > 0.8 && c.greenComponent > 0.8 && c.blueComponent > 0.8 { whitePixels += 1 }
                else if c.blueComponent > 0.8 && c.redComponent < 0.2 { bluePixels += 1 }
            }
            precondition(whitePixels > 30 && bluePixels > 30)
        }
        print("Pen & Arrow stroke width/style popover and dashed/dotted rendering checks passed")
    }
    let domain = "ZoomPinTests." + UUID().uuidString
    let store = UserDefaults(suiteName:domain)!
    defer { store.removePersistentDomain(forName:domain) }
    let settings = Settings(defaults: store)
    do {
        var changes = 0
        let observer = settings.objectWillChange.sink { changes += 1 }
        let original = settings.values
        settings.values = original
        settings.warning = ""
        settings.setLiveZoomScrollModifiers(original.liveZoomScrollModifiers)
        precondition(changes == 0)
        settings.values.zoom = 4.5
        precondition(changes == 1 && Preferences.load(from:store).zoom == 4.5)
        settings.beginRecordingScrollModifier()
        settings.handleRecordedScrollFlags([.option])
        let count = changes
        settings.handleRecordedScrollFlags([.option])
        precondition(changes == count)
        observer.cancel()
        settings.cancelRecording()
    }
    settings.values.color = 2
    settings.values.width = 7
    settings.values.tool = Tool.arrow.rawValue
    // Duplicate shortcut conflict rejected and original preserved.
    let duplicateOk = settings.change(.capture, to: ShortcutAction.zoom.defaultShortcut)
    precondition(!duplicateOk && !settings.warning.isEmpty && settings.values.shortcut(for: .capture) == ShortcutAction.capture.defaultShortcut)
    // Recording: bare key without modifier is rejected; single-modifier F6 succeeds; bare Esc cancels.
    settings.beginRecording(.capture)
    precondition(settings.recording == .capture)
    let bareA = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                                 context: nil, characters: "a", charactersIgnoringModifiers: "a", isARepeat: false, keyCode: 0)!
    precondition(settings.handleRecordedKey(bareA) && settings.recording == .capture && !settings.warning.isEmpty)
    let optF6 = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.option], timestamp: 0, windowNumber: 0,
                                 context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 97)!
    precondition(settings.handleRecordedKey(optF6) && settings.recording == nil)
    precondition(settings.values.shortcut(for: .capture)?.label == "⌥F6")
    let menuItem = NSMenuItem()
    settings.configureMenuItem(menuItem, for: .capture, title: "区域截图")
    precondition(menuItem.title == "区域截图" && menuItem.keyEquivalent == String(NSEvent.SpecialKey.f6.unicodeScalar))
    precondition(menuItem.keyEquivalentModifierMask == [.option])
    precondition(ShortcutAction.zoom.defaultShortcut.menuKeyEquivalent == "2")
    precondition(ShortcutAction.zoom.defaultShortcut.menuModifiers == [.option, .command])
    for code in Shortcut.keyNames.keys {
        precondition(Shortcut(keyCode: code, modifiers: 0).menuKeyEquivalent.count == 1)
    }
    settings.beginRecording(.draw)
    let bareEsc = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0,
                                   context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)!
    precondition(settings.handleRecordedKey(bareEsc) && settings.recording == nil)
    precondition(settings.values.shortcut(for: .draw) == ShortcutAction.draw.defaultShortcut)
    // Clear and restore default on individual shortcut.
    settings.clear(.liveZoom)
    precondition(settings.values.shortcut(for: .liveZoom) == nil && settings.label(for: .liveZoom).isEmpty)
    settings.restoreDefault(.liveZoom)
    precondition(settings.values.shortcut(for: .liveZoom) == ShortcutAction.liveZoom.defaultShortcut)
    // Live Zoom scroll modifier recording, clear and restore default.
    precondition(settings.liveZoomScrollLabel == "⌃")
    settings.beginRecordingScrollModifier()
    precondition(settings.recordingScrollModifier)
    settings.handleRecordedScrollFlags([.option])
    settings.handleRecordedScrollFlags([.option, .control])
    settings.handleRecordedScrollFlags([])
    precondition(!settings.recordingScrollModifier && settings.liveZoomScrollLabel == "⌃⌥")
    settings.clearLiveZoomScrollModifiers()
    precondition(settings.values.liveZoomScrollModifiers == 0 && settings.liveZoomScrollLabel.isEmpty)
    settings.restoreDefaultLiveZoomScrollModifiers()
    precondition(settings.liveZoomScrollLabel == "⌃")
    // Disable & re-enable global shortcuts persists cleanly.
    settings.setShortcutsDisabled(true)
    settings.configureMenuItem(menuItem, for: .capture, title: "区域截图")
    precondition(menuItem.title == "区域截图" && menuItem.keyEquivalent.isEmpty && menuItem.keyEquivalentModifierMask.isEmpty)
    precondition(settings.values.shortcutsDisabled && Settings(defaults: store).values.shortcutsDisabled)
    settings.setShortcutsDisabled(false)
    precondition(!settings.values.shortcutsDisabled && Settings(defaults: store).values == settings.values)
    let custom = Canvas(size:size, mode:.zoom, image:image, pointer:anchor, preferences:settings.values)
    let stack = custom.subviews.first!.subviews.first as! NSStackView
    precondition((stack.arrangedSubviews.first as? NSTextField)?.stringValue == "4.5×")
    settings.warning = ""
    let owner = SettingsPanel(settings)
    weak var oldWindow: NSWindow?
    weak var oldView: NSView?
    autoreleasepool {
        let first = owner.windowForDisplay()
        oldWindow = first
        oldView = first.contentView
        precondition(owner.windowForDisplay() === first)
        settings.beginRecording(.capture)
        first.close()
        precondition(settings.recording == nil)
    }
    RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    precondition(oldWindow == nil && oldView == nil)
    let panel = owner.windowForDisplay()
    precondition(settings.values.zoom == 4.5)
    let view = panel.contentView!
    view.layoutSubtreeIfNeeded()
    precondition(view.bounds.width == 480 && view.bounds.height == 680)
    if CommandLine.arguments.contains("--preview") {
        panel.orderFrontRegardless()
        RunLoop.main.run(until:Date().addingTimeInterval(0.4))
        let bitmap = view.bitmapImageRepForCachingDisplay(in:view.bounds)!
        view.cacheDisplay(in:view.bounds,to:bitmap)
        try! bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"ZoomPin-settings.png"))
    }
    panel.close()
    settings.reset()
    precondition(Preferences.load(from:store) == Preferences())
    print("ZoomPin checks passed")
}
