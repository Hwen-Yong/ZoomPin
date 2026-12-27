import AppKit

enum ScreenWindows {
    struct Entry {
        let number: Int
        let bounds: CGRect
        let layer: Int
        let alpha: CGFloat
        let ownerName: String
        let isOnscreen: Bool
    }

    private static let ignoredOwners: Set<String> = ["Window Server", "Dock"]
    private static let minimumSize: CGFloat = 24

    static func current(on screenFrame: CGRect, pinWindowNumbers: Set<Int> = []) -> [CGRect] {
        guard let list = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else { return [] }

        let entries: [Entry] = list.compactMap { info in
            guard let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsDict),
                  let layer = info[kCGWindowLayer as String] as? Int else { return nil }
            let number = info[kCGWindowNumber as String] as? Int ?? 0
            let alpha = CGFloat((info[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1)
            let ownerName = info[kCGWindowOwnerName as String] as? String ?? ""
            let isOnscreen = (info[kCGWindowIsOnscreen as String] as? Bool) ?? true
            return Entry(number: number, bounds: bounds, layer: layer, alpha: alpha,
                         ownerName: ownerName, isOnscreen: isOnscreen)
        }
        let primaryHeight = CGDisplayBounds(CGMainDisplayID()).height
        return rects(on: screenFrame, primaryHeight: primaryHeight,
                     pinWindowNumbers: pinWindowNumbers, entries: entries)
    }

    static func rects(on screenFrame: CGRect, primaryHeight: CGFloat,
                      pinWindowNumbers: Set<Int> = [], entries: [Entry]) -> [CGRect] {
        let localBounds = CGRect(origin: .zero, size: screenFrame.size)
        let dockLayer = Int(CGWindowLevelForKey(.dockWindow))
        var result = [CGRect]()
        for entry in entries {
            guard entry.isOnscreen,
                  entry.alpha > 0.01,
                  entry.layer >= 0,
                  entry.layer < dockLayer,
                  !ignoredOwners.contains(entry.ownerName) else { continue }

            // Convert Quartz global coordinates (top-left of primary display) to
            // AppKit coordinates relative to this screen's bottom-left origin.
            var local = CGRect(
                x: entry.bounds.minX - screenFrame.minX,
                y: primaryHeight - entry.bounds.maxY - screenFrame.minY,
                width: entry.bounds.width,
                height: entry.bounds.height
            )
            if pinWindowNumbers.contains(entry.number) {
                local = local.insetBy(dx: PinView.margin, dy: PinView.margin)
            }
            let clipped = local.intersection(localBounds).integral
            guard !clipped.isNull,
                  clipped.width >= minimumSize,
                  clipped.height >= minimumSize else { continue }
            if result.last != clipped {
                result.append(clipped)
            }
        }
        return result
    }
}
