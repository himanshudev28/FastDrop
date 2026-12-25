import CoreGraphics

/// Where the device bubbles go on the stage. Pure geometry, so it can be tested.
struct RadarLayout: Equatable {
    /// Bubble side at scale 1.
    static let bubble: CGFloat = 128
    /// This Mac's block: its centre sits `macInset` above the bottom of the stage.
    static let macInset: CGFloat = 70
    /// Its bottom edge is 14 pt above the stage's, the air between it and the dock.
    static let macSize = CGSize(width: 220, height: 112)
    /// Bubbles stay inside the stage height minus this: the top of This Mac's block.
    static let reserved: CGFloat = 126

    var positions: [CGPoint] = []
    var scale: CGFloat = 1
    /// More than eight devices: a scrolling grid instead of fixed places.
    var scrolls = false

    static func macCenter(in size: CGSize) -> CGPoint { CGPoint(x: size.width / 2, y: size.height - macInset) }

    static func layout(count n: Int, in size: CGSize) -> RadarLayout {
        let w = size.width, h = size.height
        let area = max(h - reserved, 1)
        guard n > 0 else { return RadarLayout() }
        guard n <= 8 else { return RadarLayout(scale: 0.78, scrolls: true) }

        /// -1...1 across a row of `count`; 0 for a row of one.
        func spread(_ i: Int, _ count: Int) -> CGFloat { count == 1 ? 0 : 2 * CGFloat(i) / CGFloat(count - 1) - 1 }
        func x(_ i: Int, _ count: Int, _ gap: CGFloat) -> CGFloat { w / 2 + (CGFloat(i) - CGFloat(count - 1) / 2) * gap }

        if n <= 4 {
            let gap = min(180, (w - 24) / CGFloat(n))
            // The last term keeps neighbours apart in a narrow stage (history panel open).
            let s = min(1, area / 172, gap / bubble)
            let half = bubble * s / 2
            let y = min(max(0.38 * h, half + 8), area - half - 28 * s)
            return RadarLayout(positions: (0..<n).map { i in
                let u = spread(i, n)
                return CGPoint(x: x(i, n, gap), y: y + 28 * s * u * u)
            }, scale: s)
        }

        let top = (n + 1) / 2
        let gap = min(170, (w - 24) / CGFloat(top))
        let s = min(1, area / 300, gap / bubble)
        let points = (0..<n).map { i -> CGPoint in
            let upper = i < top
            let count = upper ? top : n - top
            let k = upper ? i : i - top
            let u = spread(k, count)
            let y = area / 2 + ((upper ? -66 : 66) + 16 * u * u) * s
            // The curve must not push the lower row into This Mac's block.
            return CGPoint(x: x(k, count, gap), y: min(y, area - bubble * s / 2))
        }
        return RadarLayout(positions: points, scale: s)
    }
}
