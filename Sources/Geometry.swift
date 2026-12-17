import CoreGraphics

struct DisplayArea {
    let id: CGDirectDisplayID
    let bounds: CGRect
    let builtin: Bool
    var stableID: String? = nil
    var name: String = ""
}

struct DisplaySelection {
    static let builtinKey = "builtin"
    let key: String

    func resolve(in displays: [DisplayArea]) -> DisplayArea? {
        let matches = displays.filter {
            key == Self.builtinKey ? $0.builtin : (!key.isEmpty && $0.stableID == key)
        }
        return matches.count == 1 ? matches[0] : nil
    }
}

struct DisplayLayout {
    let displays: [DisplayArea]
    let targetID: CGDirectDisplayID?

    let target: DisplayArea?
    let hasExposedTargetBottom: Bool
    let needsProtection: Bool

    init(displays: [DisplayArea], targetID: CGDirectDisplayID?) {
        self.displays = displays
        self.targetID = targetID
        let matches = displays.filter { $0.id == targetID }
        let target = targetID != nil && matches.count == 1 ? matches[0] : nil
        self.target = target
        let targetEdges = target.map { Self.edges(of: $0, in: displays, band: 4) } ?? []
        self.targetEdges = targetEdges
        hasExposedTargetBottom = !targetEdges.isEmpty
        needsProtection = displays.count > 1 && !targetEdges.isEmpty
        triggers = needsProtection ? displays.filter { $0.id != targetID }.flatMap {
            Self.edges(of: $0, in: displays, band: 1)
        } : []
    }

    private struct Edge {
        let x: Range<CGFloat>
        let y: Range<CGFloat>

        func contains(_ point: CGPoint) -> Bool {
            y.contains(point.y) && x.contains(point.x)
        }
    }

    private let targetEdges: [Edge]
    private let triggers: [Edge]

    // Subtract lower displays once per snapshot. Store endpoints directly so
    // reconstruction from widths never rounds across a fractional boundary.
    private static func edges(of screen: DisplayArea, in displays: [DisplayArea], band: CGFloat) -> [Edge] {
        let r = screen.bounds
        guard r.width > 0, r.height > 0 else { return [] }
        let y = max(r.minY, r.maxY - band)..<r.maxY
        let coverage = displays.filter {
            $0.id != screen.id && $0.bounds.minY <= r.maxY && $0.bounds.maxY > r.maxY
        }.map {
            (max(r.minX, $0.bounds.minX), min(r.maxX, $0.bounds.maxX))
        }.filter { $0.0 < $0.1 }.sorted { $0.0 < $1.0 }
        var edges: [Edge] = []
        var cursor = r.minX
        for (start, end) in coverage {
            if cursor < start { edges.append(Edge(x: cursor..<start, y: y)) }
            cursor = max(cursor, end)
        }
        if cursor < r.maxX { edges.append(Edge(x: cursor..<r.maxX, y: y)) }
        return edges
    }

    func isNonTargetTrigger(_ point: CGPoint) -> Bool {
        triggers.contains { $0.contains(point) }
    }

    func isTargetBottom(_ point: CGPoint) -> Bool {
        targetEdges.contains { $0.contains(point) }
    }
}
