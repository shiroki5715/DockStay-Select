import CoreGraphics
import Foundation

private func display(
    _ id: CGDirectDisplayID,
    x: CGFloat,
    y: CGFloat,
    width: CGFloat,
    height: CGFloat,
    builtin: Bool = false
) -> DisplayArea {
    DisplayArea(id: id, bounds: CGRect(x: x, y: y, width: width, height: height), builtin: builtin)
}

@main
private enum GeometryTests {
    static func main() throws {
        var runner = TestRunner()

        let wideExternal = display(1, x: 0, y: 0, width: 3000, height: 1000)
        let centeredBuiltin = display(2, x: 900, y: 1000, width: 1200, height: 800, builtin: true)
        let centered = DisplayLayout(displays: [wideExternal, centeredBuiltin], targetID: 2)
        try runner.expect(centered.isNonTargetTrigger(CGPoint(x: 100, y: 999.5)), "left exposed external edge should be protected")
        try runner.expect(centered.isNonTargetTrigger(CGPoint(x: 2800, y: 999.5)), "right exposed external edge should be protected")
        try runner.expect(!centered.isNonTargetTrigger(CGPoint(x: 1500, y: 999.5)), "edge touching the built-in display below must remain passable")

        let lowerExternal = display(3, x: 500, y: 1000, width: 500, height: 500)
        let sideBuiltin = display(4, x: 3200, y: 0, width: 800, height: 600, builtin: true)
        let externalPassage = DisplayLayout(displays: [wideExternal, lowerExternal, sideBuiltin], targetID: 4)
        try runner.expect(!externalPassage.isNonTargetTrigger(CGPoint(x: 750, y: 999.5)), "an external display below must also keep the boundary passable")
        try runner.expect(externalPassage.isNonTargetTrigger(CGPoint(x: 250, y: 999.5)), "an uncovered part of the same bottom edge should remain protected")

        let upperBuiltin = display(5, x: 0, y: 0, width: 1440, height: 900, builtin: true)
        let lowerWideExternal = display(6, x: -280, y: 900, width: 2000, height: 1100)
        let builtinAbove = DisplayLayout(displays: [upperBuiltin, lowerWideExternal], targetID: 5)
        try runner.expect(!builtinAbove.isNonTargetTrigger(CGPoint(x: 700, y: 899.5)), "the built-in display's own bottom edge is never an external trigger")
        try runner.expect(!builtinAbove.isNonTargetTrigger(CGPoint(x: 700, y: 1999.5)), "a fully blocked target must not suppress input elsewhere")
        try runner.expect(!builtinAbove.isTargetBottom(CGPoint(x: 700, y: 899)), "a target boundary with another display below is not an exposed bottom")

        let negativeExternal = display(7, x: -2560, y: -440, width: 2560, height: 1440)
        let negativeBuiltin = display(8, x: -800, y: 1000, width: 800, height: 500, builtin: true)
        let negativeLayout = DisplayLayout(displays: [negativeExternal, negativeBuiltin], targetID: 8)
        try runner.expect(negativeLayout.isNonTargetTrigger(CGPoint(x: -2000, y: 999.25)), "negative global coordinates should be handled")
        try runner.expect(!negativeLayout.isNonTargetTrigger(CGPoint(x: -400, y: 999.25)), "negative-coordinate boundary with a display below should pass")

        let noBuiltin = DisplayLayout(displays: [wideExternal, lowerExternal], targetID: nil)
        try runner.expect(!noBuiltin.needsProtection, "a layout without a built-in display needs no protection")
        try runner.expect(!noBuiltin.isNonTargetTrigger(CGPoint(x: 100, y: 999.5)), "a layout without a built-in display must not suppress input")
        let builtinOnly = DisplayLayout(displays: [centeredBuiltin], targetID: 2)
        try runner.expect(!builtinOnly.needsProtection, "a one-display built-in layout needs no protection")
        try runner.expect(!builtinOnly.isNonTargetTrigger(CGPoint(x: 1000, y: 1799.5)), "a one-display layout has no external trigger")

        try runner.expect(centered.isNonTargetTrigger(CGPoint(x: wideExternal.bounds.minX, y: wideExternal.bounds.maxY - 1)), "minimum x and the first point in the 1pt band are included")
        try runner.expect(!centered.isNonTargetTrigger(CGPoint(x: wideExternal.bounds.maxX, y: wideExternal.bounds.maxY - 0.5)), "maximum x is excluded")
        try runner.expect(!centered.isNonTargetTrigger(CGPoint(x: 100, y: wideExternal.bounds.maxY)), "maximum y is excluded")
        try runner.expect(!centered.isNonTargetTrigger(CGPoint(x: 100, y: wideExternal.bounds.maxY - 1.01)), "points outside the 1pt band pass through")
        try runner.expect(centered.isTargetBottom(CGPoint(x: centeredBuiltin.bounds.minX, y: centeredBuiltin.bounds.maxY - 4)), "built-in bottom includes its minimum x and 4pt band boundary")
        try runner.expect(!centered.isTargetBottom(CGPoint(x: centeredBuiltin.bounds.maxX, y: centeredBuiltin.bounds.maxY - 1)), "built-in bottom excludes maximum x")
        try runner.expect(!centered.isTargetBottom(CGPoint(x: 1000, y: centeredBuiltin.bounds.maxY)), "built-in bottom excludes maximum y")

        let scaledExternal = display(9, x: -1512.5, y: 37.5, width: 1512.5, height: 982.5)
        let scaledBuiltin = display(10, x: -300.25, y: 1020, width: 1470, height: 956, builtin: true)
        let mixedLogicalBounds = DisplayLayout(displays: [scaledExternal, scaledBuiltin], targetID: 10)
        try runner.expect(mixedLogicalBounds.isNonTargetTrigger(CGPoint(x: -1512.5, y: 1019.5)), "fractional logical bounds should preserve the exposed-edge calculation")
        try runner.expect(!mixedLogicalBounds.isNonTargetTrigger(CGPoint(x: -0.25, y: 1019.5)), "a touching fractional boundary should remain passable")

        let externalTarget = DisplayLayout(displays: [wideExternal, centeredBuiltin], targetID: 1)
        try runner.expect(externalTarget.needsProtection, "an external target with a partially exposed bottom needs protection")
        try runner.expect(externalTarget.isNonTargetTrigger(CGPoint(x: 1000, y: 1799.5)), "a non-target built-in display must be protected")
        try runner.expect(!externalTarget.isNonTargetTrigger(CGPoint(x: 100, y: 999.5)), "the selected external display must never be suppressed")
        try runner.expect(externalTarget.isTargetBottom(CGPoint(x: 100, y: 996)), "the exposed target 4pt band is accepted")
        try runner.expect(!externalTarget.isTargetBottom(CGPoint(x: 1500, y: 999.5)), "the covered portion of the target bottom is not accepted")
        try runner.expect(!externalTarget.isTargetBottom(CGPoint(x: 100, y: 995.99)), "points beyond the target 4pt band are excluded")

        let externalOnly = DisplayLayout(displays: [wideExternal, lowerExternal], targetID: 3)
        try runner.expect(externalOnly.needsProtection, "external-only configurations support a selected target")
        try runner.expect(externalOnly.isNonTargetTrigger(CGPoint(x: 100, y: 999.5)), "another external screen is protected without a built-in screen")
        try runner.expect(!builtinAbove.hasExposedTargetBottom, "a fully covered target bottom is unavailable")
        try runner.expect(!builtinAbove.needsProtection, "a fully covered target stops protection")
        try runner.expect(externalTarget.hasExposedTargetBottom, "a partly covered target remains available")
        try runner.expect(mixedLogicalBounds.hasExposedTargetBottom, "fractional target bounds remain available")

        let fractionalTarget = display(11, x: -100.5, y: -20.25, width: 100, height: 20)
        let lowerLeft = display(12, x: -110, y: -0.25, width: 60, height: 50)
        let lowerRight = display(13, x: -50, y: -0.25, width: 60, height: 50)
        let jointlyCovered = DisplayLayout(displays: [fractionalTarget, lowerLeft, lowerRight], targetID: 11)
        try runner.expect(!jointlyCovered.hasExposedTargetBottom, "adjacent lower displays jointly cover an entire bottom")
        let gappedRight = display(13, x: -49.75, y: -0.25, width: 60, height: 50)
        let fractionalGap = DisplayLayout(displays: [fractionalTarget, lowerLeft, gappedRight], targetID: 11)
        try runner.expect(fractionalGap.hasExposedTargetBottom, "a quarter-point gap must count as exposed")
        try runner.expect(fractionalGap.isTargetBottom(CGPoint(x: -49.875, y: -0.5)), "a negative-coordinate fractional gap accepts the target bottom")
        try runner.expect(!fractionalGap.isTargetBottom(CGPoint(x: -50.125, y: -0.5)), "the covered side of a fractional gap is excluded")
        // Compare cached bands to the direct point test, including overlapping
        // coverage, a fractional gap and a screen shorter than either band.
        let thin = display(31, x: -20, y: -0.5, width: 40, height: 0.5)
        let screens = [thin, display(32, x: -16, y: 0, width: 8, height: 10),
                       display(33, x: -12, y: 0, width: 12, height: 10),
                       display(34, x: 0.25, y: 0, width: 12, height: 10)]
        for id: CGDirectDisplayID in [31, 32] {
            let layout = DisplayLayout(displays: screens, targetID: id)
            for x: CGFloat in [-20, -16, -12, -8, -1, 0, 0.125, 0.25, 12.25, 20] {
                for y: CGFloat in [-1, -0.5, -0.25, 0, 6, 9, 10] {
                    let p = CGPoint(x: x, y: y)
                    func hits(_ screen: DisplayArea, band: CGFloat) -> Bool {
                        let bottom = screen.bounds.maxY
                        return screen.bounds.contains(p) && y >= bottom - band &&
                            !screens.contains { $0.id != screen.id && $0.bounds.contains(CGPoint(x: x, y: bottom)) }
                    }
                    let targetHit = screens.contains { $0.id == id && hits($0, band: 4) }
                    let trigger = screens.contains { $0.id != id && hits($0, band: 1) }
                    try runner.expect(layout.isTargetBottom(p) == targetHit, "target band at \(p) for \(id)")
                    try runner.expect(layout.isNonTargetTrigger(p) == trigger, "trigger band at \(p) for \(id)")
                }
            }
        }

        let disconnected = DisplayLayout(displays: [wideExternal, centeredBuiltin], targetID: 999)
        try runner.expect(disconnected.target == nil && !disconnected.needsProtection, "missing target IDs do not fall back to another screen")
        let duplicateID = DisplayLayout(displays: [centeredBuiltin, centeredBuiltin], targetID: 2)
        try runner.expect(duplicateID.target == nil && !duplicateID.needsProtection, "ambiguous display IDs stop protection")

        var first = display(21, x: 0, y: 0, width: 100, height: 100)
        first.stableID = "uuid-a"
        first.name = "Same monitor"
        var second = display(22, x: 100, y: 0, width: 100, height: 100)
        second.stableID = "uuid-b"
        second.name = "Same monitor"
        let selection = DisplaySelection(key: "uuid-a")
        try runner.expect(selection.resolve(in: [second, first])?.id == 21, "same names and reordered connections must resolve by stable ID")
        let reconnected = DisplayArea(id: 77, bounds: first.bounds, builtin: false, stableID: "uuid-a", name: first.name)
        try runner.expect(selection.resolve(in: [second, reconnected])?.id == 77, "stable selection survives a changed runtime display ID")
        try runner.expect(selection.resolve(in: [second, centeredBuiltin]) == nil, "disconnecting the target must not fall back to another external or built-in screen")
        try runner.expect(selection.resolve(in: [first, reconnected]) == nil, "duplicate stable IDs cannot resolve safely")
        try runner.expect(selection.resolve(in: [wideExternal]) == nil, "a display without a stable ID cannot resolve an external selection")
        try runner.expect(DisplaySelection(key: "").resolve(in: [wideExternal]) == nil, "an empty selection does not match missing IDs")
        let builtinSelection = DisplaySelection(key: DisplaySelection.builtinKey)
        try runner.expect(builtinSelection.resolve(in: [first, centeredBuiltin])?.id == 2, "built-in mode resolves the unique built-in screen without a UUID")
        try runner.expect(builtinSelection.resolve(in: [first, second]) == nil, "built-in mode does not fall back in external-only configurations")
        try runner.expect(builtinSelection.resolve(in: [centeredBuiltin, upperBuiltin]) == nil, "multiple built-in candidates cannot resolve safely")

        print("GeometryTests: \(runner.count) assertions passed")
    }
}
