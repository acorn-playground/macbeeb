// The "follow the pointer" mouse mode: the BBC's pointer can't be seen, so
// it's driven against the display area's edges to know where it is, and
// moved with the host's in between.

import Testing
@testable import BeebCore
@testable import BeebHost

struct PointerFollowerTests {
    let area = TVOutput.Area(x: 100, y: 40, width: 640, height: 512)
    let mouse = EmulatorHost.Mouse(inUse: true, tvPixelsPerCount: 2, idle: true)
    var push: Int { PointerFollower.push(area, mouse) }

    @Test func comingOnDrivesIntoTheNearestCornerThenOut() {
        var f = PointerFollower()
        // Top left quarter: up and left, as far as it goes.
        let first = f.update(pointer: (200, 100), area: area, mouse: mouse, now: 0)
        #expect(first?.dx == -push && first?.dy == -push)
        #expect(f.isHoming)
        // Nothing more until the mouse has sent them.
        #expect(f.update(pointer: (200, 100), area: area, mouse: mouse, now: 0.01) == nil)
        var busy = mouse
        busy.idle = false
        #expect(f.update(pointer: (200, 100), area: area, mouse: busy, now: 0.2) == nil)
        // Then out to the pointer: 100 pixels across at 2 a count, and 60
        // rows down, each 25/24 of a pixel.
        let out = f.update(pointer: (200, 100), area: area, mouse: mouse, now: 0.3)
        #expect(out?.dx == 50 && out?.dy == 31)
        #expect(!f.isHoming)
    }

    @Test func bottomRightQuarterHomesDownAndRight() {
        var f = PointerFollower()
        let first = f.update(pointer: (700, 500), area: area, mouse: mouse, now: 0)
        #expect(first?.dx == push && first?.dy == push)
    }

    @Test func homingGivesUpWaitingInTheEnd() {
        var f = PointerFollower()
        var busy = mouse
        busy.idle = false
        _ = f.update(pointer: (200, 100), area: area, mouse: busy, now: 0)
        #expect(f.update(pointer: (200, 100), area: area, mouse: busy, now: 0.5) == nil)
        #expect(f.update(pointer: (200, 100), area: area, mouse: busy, now: 1.1) != nil)
    }

    /// Following, with homing done.
    func following(at pointer: (x: Double, y: Double)) -> PointerFollower {
        var f = PointerFollower()
        _ = f.update(pointer: pointer, area: area, mouse: mouse, now: 0)
        _ = f.update(pointer: pointer, area: area, mouse: mouse, now: 1)
        return f
    }

    @Test func movementBecomesCountsWithoutLosingFractions() {
        var f = following(at: (300, 300))
        var total = 0
        for i in 1...10 {
            total += f.update(pointer: (300 + Double(i) * 0.5, 300), area: area, mouse: mouse, now: 2)?.dx ?? 0
        }
        // Five pixels: two whole counts, half a count still to come.
        #expect(total == 2)
        #expect(f.update(pointer: (306, 300), area: area, mouse: mouse, now: 2)?.dx == 1)
    }

    @Test func goingPastAnEdgeDrivesAgainstItOnce() {
        var f = following(at: (300, 300))
        // Into the left border.
        let left = f.update(pointer: (50, 300), area: area, mouse: mouse, now: 2)
        #expect(left?.dx == -push && left?.dy == 0)
        #expect(f.update(pointer: (40, 300), area: area, mouse: mouse, now: 2) == nil)
        // Back in: from the edge.
        let back = f.update(pointer: (120, 300), area: area, mouse: mouse, now: 2)
        #expect(back?.dx == 10)
    }

    @Test func leavingDrivesAgainstTheNearestEdge() {
        var f = following(at: (300, 300))
        _ = f.update(pointer: (745, 300), area: area, mouse: mouse, now: 2)
        // Already against the right edge: nothing more.
        #expect(f.update(pointer: nil, area: area, mouse: mouse, now: 2) == nil)

        var g = following(at: (400, 60))
        let leave = g.update(pointer: nil, area: area, mouse: mouse, now: 2)
        #expect(leave?.dx == 0 && leave?.dy == -push)
    }

    @Test func comingBackWithAButtonHeldCarriesOn() {
        var f = following(at: (300, 300))
        _ = f.update(pointer: (50, 300), area: area, mouse: mouse, now: 2)
        _ = f.update(pointer: nil, area: area, mouse: mouse, buttonsHeld: true, now: 2)
        // No corner: on from the left edge.
        let back = f.update(pointer: (110, 300), area: area, mouse: mouse, buttonsHeld: true, now: 2)
        #expect(back?.dx == 5 && back?.dy == 0)
        #expect(!f.isHoming)
    }

    @Test func nothingWhileTheSoftwareIgnoresTheMouse() {
        var f = PointerFollower()
        var idleMouse = mouse
        idleMouse.inUse = false
        #expect(f.update(pointer: (300, 300), area: area, mouse: idleMouse, now: 0) == nil)
        #expect(f.update(pointer: (300, 300), area: nil, mouse: mouse, now: 0) == nil)
    }

    @Test func modeSevenAndModeZeroHaveDisplayAreas() {
        for mode in [0, 7] {
            let m = bootModelB()
            let tv = TVOutput()
            m.tv = tv
            m.type("MODE \(mode)\r")
            m.run(seconds: 1)
            let a = tv.lastDisplayArea
            #expect(a != nil, "mode \(mode)")
            if let a {
                // Inside the picture, with a border around it.
                #expect(a.x > 0 && a.y > 0 && a.x + a.width < TVOutput.width && a.y + a.height < TVOutput.height, "mode \(mode): \(a)")
                #expect(a.width > 400 && a.height > 400, "mode \(mode): \(a)")
            }
        }
    }
}
