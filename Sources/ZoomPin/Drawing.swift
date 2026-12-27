import AppKit

func between(_ a: CGPoint, _ b: CGPoint) -> CGRect {
    CGRect(x: min(a.x,b.x), y: min(a.y,b.y), width: abs(a.x-b.x), height: abs(a.y-b.y))
}

struct Viewport {
    let size: CGSize
    private(set) var scale: CGFloat = 1
    private(set) var offset = CGPoint.zero

    func source(_ p: CGPoint) -> CGPoint {
        CGPoint(x: (p.x-offset.x)/scale, y: (p.y-offset.y)/scale)
    }

    mutating func zoom(_ factor: CGFloat, at p: CGPoint) {
        let anchor = source(p)
        scale = min(12, max(1, scale*factor))
        move(to: CGPoint(x: p.x-anchor.x*scale, y: p.y-anchor.y*scale))
    }

    mutating func follow(_ p: CGPoint) {
        move(to: CGPoint(x: p.x*(1-scale), y: p.y*(1-scale)))
    }

    mutating func move(to p: CGPoint) {
        offset = CGPoint(x: min(0,max(size.width*(1-scale),p.x)),
                         y: min(0,max(size.height*(1-scale),p.y)))
    }
}

enum Tool: Int, CaseIterable {
    case pen, arrow, box, oval, marker, text
    var icon: String { ["pencil","arrow.up.right","rectangle","circle","highlighter","character"][rawValue] }
    var title: String { ["画笔","箭头","矩形","椭圆","荧光笔","文字"][rawValue] }
}

enum LineStyle: Int, CaseIterable {
    case solid, dashed, dotted
    var title: String { ["直线", "虚线", "点状"][rawValue] }

    func apply(to path: NSBezierPath, width: CGFloat) {
        let w = max(width, 0.5)
        switch self {
        case .solid:
            break
        case .dashed:
            let pattern: [CGFloat] = [w * 3.4, w * 2.8]
            path.setLineDash(pattern, count: pattern.count, phase: 0)
        case .dotted:
            let pattern: [CGFloat] = [0.01, w * 2.5]
            path.setLineDash(pattern, count: pattern.count, phase: 0)
        }
    }
}

struct Mark {
    let tool: Tool
    let color: NSColor
    let width: CGFloat
    var points: [CGPoint]
    var text: String = ""
    var style: LineStyle = .solid

    func paint() {
        guard let a = points.first, let b = points.last else { return }
        let rect = between(a,b)
        var path = NSBezierPath()
        switch tool {
        case .text:
            (text as NSString).draw(at: a, withAttributes: [
                .font: NSFont.systemFont(ofSize: width, weight: .medium), .foregroundColor: color
            ])
            return
        case .box: path = NSBezierPath(rect: rect)
        case .oval: path = NSBezierPath(ovalIn: rect)
        case .arrow:
            let shaft = NSBezierPath()
            shaft.move(to: a)
            shaft.line(to: b)
            shaft.lineWidth = width
            shaft.lineJoinStyle = .round
            shaft.lineCapStyle = .round
            style.apply(to: shaft, width: width)
            color.setStroke()
            shaft.stroke()

            let head = NSBezierPath()
            let angle = atan2(b.y-a.y,b.x-a.x)
            let length = min(width*5, hypot(b.x-a.x,b.y-a.y)*0.5)
            for delta in [-0.48,0.48] {
                head.move(to: b)
                head.line(to: CGPoint(x: b.x-length*cos(angle+delta), y: b.y-length*sin(angle+delta)))
            }
            head.lineWidth = width
            head.lineJoinStyle = .round
            head.lineCapStyle = .round
            head.stroke()
            return
        case .pen, .marker:
            path.move(to: a)
            for p in points.dropFirst() { path.line(to: p) }
            if points.count == 1 { path.relativeLine(to: CGPoint(x: 0.01,y: 0)) }
        }
        path.lineWidth = tool == .marker ? width*5 : width
        path.lineJoinStyle = .round
        path.lineCapStyle = .round
        if tool == .pen { style.apply(to: path, width: width) }
        (tool == .marker ? color.withAlphaComponent(0.38) : color).setStroke()
        path.stroke()
    }
}

struct Scene {
    var background: NSImage?
    var viewport: Viewport
    var marks = [Mark]()

    func paint() {
        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: viewport.offset.x, yBy: viewport.offset.y)
        transform.scale(by: viewport.scale)
        transform.concat()
        background?.draw(in: CGRect(origin: .zero, size: viewport.size))
        marks.forEach { $0.paint() }
        NSGraphicsContext.restoreGraphicsState()
    }

    func render(_ rect: CGRect, density: CGFloat) -> NSBitmapImageRep? {
        // Drain temporary drawing contexts before the caller encodes or pins the result.
        autoreleasepool { renderBitmap(rect, density: density) }
    }

    private func renderBitmap(_ rect: CGRect, density: CGFloat) -> NSBitmapImageRep? {
        let w = Int((rect.width*density).rounded()), h = Int((rect.height*density).rounded())
        guard w > 0, h > 0, let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
            pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
            let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        ctx.cgContext.scaleBy(x: CGFloat(w)/rect.width, y: CGFloat(h)/rect.height)
        ctx.cgContext.translateBy(x: -rect.minX, y: -rect.minY)
        paint()
        NSGraphicsContext.restoreGraphicsState()
        rep.size = rect.size
        return rep
    }
}
