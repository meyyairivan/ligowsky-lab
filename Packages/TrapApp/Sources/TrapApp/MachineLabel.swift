import TrapCore

/// Angle and height of a trap machine as the Record screen's direction buttons show them.
///
/// Left and Right show the angle alone ("45° · 3.0 m"): the button already names the side. Straight names its side
/// because the middle machine is often a few degrees off centre ("5° R · 2.2 m"); a true centre machine is "0° · 2.2 m".
/// A Left or Right machine thrown to the other side (no ISSF scheme has one) would also name its side.
enum MachineLabel {
    /// Second line of a direction button, e.g. "45° · 3.0 m", "5° R · 2.2 m", "0° · 1.75 m".
    static func button(_ m: TrapMachine, direction: Direction) -> String {
        "\(angle(m, direction: direction)) · \(height(m.height)) m"
    }

    /// VoiceOver text, e.g. "45 degrees, height 3.0 metres", "5 degrees right, height 2.2 metres".
    static func spoken(_ m: TrapMachine, direction: Direction) -> String {
        let side = showsSide(m, direction: direction) ? (m.side == "R" ? " right" : " left") : ""
        return "\(m.angle) degrees\(side), height \(height(m.height)) metres"
    }

    private static func angle(_ m: TrapMachine, direction: Direction) -> String {
        showsSide(m, direction: direction) ? "\(m.angle)° \(m.side)" : "\(m.angle)°"
    }

    private static func showsSide(_ m: TrapMachine, direction: Direction) -> Bool {
        guard m.side != "C", m.angle != 0 else { return false }
        switch direction {
        case .straight: return true
        case .right: return m.side != "R"
        case .left: return m.side != "L"
        }
    }

    /// One decimal at least ("3.0", "2.2"); two when the scheme table has two ("1.75", "2.25").
    static func height(_ h: Double) -> String {
        let tenths = (h * 10).rounded()
        return abs(h * 10 - tenths) < 0.001 ? String(format: "%.1f", h) : String(format: "%.2f", h)
    }
}
