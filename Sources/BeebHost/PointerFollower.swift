import BeebCore

/// Moves the BBC's pointer with the host's, for a mouse mode that leaves the
/// host's pointer free rather than capturing it.
///
/// The AMX mouse only counts movement, and the software draws its own
/// pointer, so the BBC's pointer can't be seen and steered, as the
/// Archimedes' can. Instead this keeps track of where it should be, sending
/// the host's movement over the display area as counts, and puts it right
/// against the edges, which the software stops it at: coming onto the
/// display area, it drives the BBC's pointer into the nearest corner and
/// then out to the host's; reaching an edge, or leaving, it drives it
/// against that edge. How far a count moves the pointer is up to the
/// software (`EmulatorHost.Mouse.tvPixelsPerCount` is a guess for most), so
/// in between the two can drift apart, until the next edge.
public struct PointerFollower: Sendable {
    /// What it's doing.
    enum State: Equatable {
        /// Not over the display area (or the software isn't using the mouse).
        case away
        /// Driving the pointer into a corner, since a time (seconds).
        case homing(since: Double)
        case following
    }

    private(set) var state = State.away
    /// Where the BBC's pointer is taken to be, in TV pixels, once known.
    private(set) var at = (x: 0.0, y: 0.0)
    private var known = false
    /// The edge each axis was last driven against: -1 (left, top), 1 (right,
    /// bottom) or 0 (none).
    private var pinned = (x: 0, y: 0)
    /// Where the host's pointer was last, in TV pixels.
    private var target: (x: Double, y: Double)?

    /// A TV row's height in TV pixels' widths, as the picture's drawn.
    static let rowWidth = 25.0 / 24
    /// Seconds homing waits at least, for the host to have taken the counts
    /// and for the mouse to report it's sent them; and at most, should the
    /// software stop taking them.
    static let minHoming = 0.05, maxHoming = 1.0

    public init() {}

    /// Whether it's waiting for the pointer to reach a corner: call `update`
    /// again (from a timer) until it isn't.
    public var isHoming: Bool {
        if case .homing = state { return true }
        return false
    }

    /// The host's pointer is at a TV pixel (nil: off the picture). Returns
    /// the counts to send the mouse, right and down positive, if any.
    /// While `buttonsHeld` (a drag), coming back onto the display area
    /// carries on from where the pointer was left rather than driving it
    /// into a corner, which would drag whatever it's dragging there.
    public mutating func update(pointer: (x: Double, y: Double)?, area: TVOutput.Area?, mouse: EmulatorHost.Mouse,
                                buttonsHeld: Bool = false, now: Double) -> (dx: Int, dy: Int)? {
        guard mouse.inUse, let area, area.width > 0, area.height > 0 else {
            state = .away
            target = nil
            known = false
            return nil
        }
        let push = Self.push(area, mouse)
        guard let pointer else {
            // Leaving: against the edge it's nearest.
            defer { state = .away; target = nil }
            guard state == .following else { return nil }
            let left = at.x - Double(area.x), right = Double(area.x + area.width - 1) - at.x
            let top = (at.y - Double(area.y)) * Self.rowWidth, bottom = (Double(area.y + area.height - 1) - at.y) * Self.rowWidth
            switch min(left, right, top, bottom) {
            case left: return pinned.x == -1 ? nil : (-push, 0)
            case right: return pinned.x == 1 ? nil : (push, 0)
            case top: return pinned.y == -1 ? nil : (0, -push)
            default: return pinned.y == 1 ? nil : (0, push)
            }
        }
        target = pointer
        switch state {
        case .away where buttonsHeld && known:
            state = .following
        case .away:
            // Into the nearest corner.
            let right = pointer.x >= Double(area.x) + Double(area.width) / 2
            let bottom = pointer.y >= Double(area.y) + Double(area.height) / 2
            pinned = (right ? 1 : -1, bottom ? 1 : -1)
            at = Self.edges(area, pinned)
            known = true
            state = .homing(since: now)
            return (pinned.x * push, pinned.y * push)
        case .homing(let since):
            let elapsed = now - since
            guard elapsed >= Self.maxHoming || (elapsed >= Self.minHoming && mouse.idle) else { return nil }
            state = .following
        case .following:
            break
        }
        return follow(pointer, area: area, mouse: mouse, push: push)
    }

    /// Counts to take the pointer to `pointer`, or against the edge it's
    /// past.
    private mutating func follow(_ pointer: (x: Double, y: Double), area: TVOutput.Area, mouse: EmulatorHost.Mouse,
                                 push: Int) -> (dx: Int, dy: Int)? {
        let scale = (x: mouse.tvPixelsPerCount, y: mouse.tvPixelsPerCount / Self.rowWidth)
        func axis(_ to: Double, _ low: Int, _ size: Int, _ at: inout Double, _ pinned: inout Int, _ scale: Double) -> Int {
            let side = to < Double(low) ? -1 : to > Double(low + size - 1) ? 1 : 0
            if side != 0 {
                at = side < 0 ? Double(low) : Double(low + size - 1)
                defer { pinned = side }
                return pinned == side ? 0 : side * push
            }
            pinned = 0
            let counts = Int(((to - at) / scale).rounded(.towardZero))
            at += Double(counts) * scale
            return counts
        }
        let dx = axis(pointer.x, area.x, area.width, &at.x, &pinned.x, scale.x)
        let dy = axis(pointer.y, area.y, area.height, &at.y, &pinned.y, scale.y)
        return dx == 0 && dy == 0 ? nil : (dx, dy)
    }

    /// Counts that take the pointer from one side of the picture to the
    /// other, and more, whatever the software makes of a count.
    static func push(_ area: TVOutput.Area, _ mouse: EmulatorHost.Mouse) -> Int {
        min(1024, Int(2 * Double(TVOutput.width) / max(0.5, mouse.tvPixelsPerCount)))
    }

    /// The corner or edges of `area` that `sides` name.
    static func edges(_ area: TVOutput.Area, _ sides: (x: Int, y: Int)) -> (x: Double, y: Double) {
        (Double(sides.x < 0 ? area.x : area.x + area.width - 1), Double(sides.y < 0 ? area.y : area.y + area.height - 1))
    }

    /// Whether a TV pixel is in the display area.
    public static func contains(_ area: TVOutput.Area?, _ point: (x: Double, y: Double)) -> Bool {
        guard let area else { return false }
        return point.x >= Double(area.x) && point.x < Double(area.x + area.width)
            && point.y >= Double(area.y) && point.y < Double(area.y + area.height)
    }
}
