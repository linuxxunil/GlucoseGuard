import Foundation

public struct InsulinDose: Hashable, Sendable {
    public let time: Date
    public let units: Double

    public init(time: Date, units: Double) {
        self.time = time
        self.units = units
    }
}

/// Estimates rapid-acting insulin still working, assuming linear decay over the duration of action.
public enum IOBCalculator {
    public static func iob(doses: [InsulinDose], now: Date, diaHours: Double) -> Double {
        guard diaHours > 0 else { return 0 }
        let dia = diaHours * 3600
        return doses.reduce(0) { total, dose in
            let elapsed = now.timeIntervalSince(dose.time)
            guard elapsed >= 0, elapsed < dia, dose.units > 0 else { return total }
            return total + dose.units * (1 - elapsed / dia)
        }
    }
}
