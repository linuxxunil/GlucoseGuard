import Foundation

/// Plain-text probe summary the user can share. Contains counts, intervals and latencies only,
/// never glucose values or per-reading timestamps.
public enum DiagnosticsSummary {
    public static func text(
        sources: [SourceDiagnostics],
        latencyRecords: [LatencyRecord],
        cgmAppUpdated: Int,
        cgmAppNotUpdated: Int,
        windowDays: Int,
        freshnessMinutes: Double,
        now: Date
    ) -> String {
        var lines: [String] = []
        lines.append("守護血糖 診斷摘要")
        lines.append("分析期間：最近 \(windowDays) 天；新鮮度門檻：\(fmt(freshnessMinutes, 0)) 分鐘")
        lines.append("")

        if sources.isEmpty {
            lines.append("[血糖資料] 沒有讀到任何血糖樣本")
        }
        for s in sources {
            lines.append("[來源] \(s.source.isEmpty ? "（未命名）" : s.source)")
            lines.append("筆數：\(s.totalCount)；有資料的天數：\(s.days.count)")
            lines.append("間隔中位數：\(fmt(s.medianIntervalMinutes)) 分鐘")
            lines.append("缺口（>\(fmt(ReadingDiagnostics.defaultGapThresholdMinutes, 0)) 分鐘）：\(s.gapCount) 次；最長 \(fmt(s.longestGapMinutes, 0)) 分鐘")
            lines.append("最新讀數距今：\(fmt(s.minutesSinceLatest(now: now), 0)) 分鐘")
            lines.append("")
        }

        lines.append("[同步延遲]（App 第一次讀到 − 量測時間；最近 \(LatencyStats.summaryWindowDays) 天）")
        lines.append("全部：\(describe(LatencyStats.summary(of: latencyRecords, now: now)))")
        for mode in AcquisitionMode.allCases where mode != .initialLoad {
            let s = LatencyStats.summary(of: latencyRecords, now: now, modes: [mode])
            lines.append("\(mode.displayName)：\(describe(s))")
        }
        lines.append("")

        lines.append("[打開安耐糖後]")
        lines.append("「健康」有更新 \(cgmAppUpdated) 次；沒更新 \(cgmAppNotUpdated) 次")
        return lines.joined(separator: "\n")
    }

    static func describe(_ s: LatencySummary) -> String {
        guard s.hasSamples else { return "尚無樣本" }
        return "樣本 \(s.sampleCount)，中位數 \(fmt(s.medianMinutes)) 分鐘，P90 \(fmt(s.p90Minutes)) 分鐘"
    }

    static func fmt(_ v: Double?, _ digits: Int = 1) -> String {
        guard let v else { return "-" }
        return String(format: "%.\(digits)f", v)
    }
}
