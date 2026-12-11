import SwiftUI
import GlucoseCore

/// First-time cycle setup: typical cycle and period length plus the most recent period.
struct CycleSetupSection: View {
    let model: MealModel

    @State private var cycleLength = CycleProfile.defaultCycleLength
    @State private var periodLength = CycleProfile.defaultPeriodLength
    @State private var lastStart = Calendar.current.startOfDay(for: .now)
    @State private var hasEnded = true
    @State private var lastEnd = Calendar.current.startOfDay(for: .now)
    @State private var error: String?

    var body: some View {
        Section {
            Stepper("典型週期：\(cycleLength) 天", value: $cycleLength, in: CycleBaseline.cycleRange)
            Stepper("典型月經：\(periodLength) 天", value: $periodLength, in: CycleBaseline.periodRange)
            DatePicker("最近一次月經開始", selection: $lastStart, in: ...Date.now, displayedComponents: .date)
            Toggle("已經結束", isOn: $hasEnded)
            if hasEnded {
                DatePicker("結束日", selection: $lastEnd, in: lastStart...Date.now, displayedComponents: .date)
            }
            if let error {
                Text(error).foregroundStyle(.red)
            }
            Button("儲存") { save() }
        } header: {
            Text("首次設定月經週期")
        } footer: {
            Text("先填大概的數字即可，之後會依你的實際紀錄修正。排卵日不需要知道，會由週期推估。")
        }
        .onChange(of: lastStart) { _, start in
            if lastEnd < start { lastEnd = start }
        }
    }

    private func save() {
        error = nil
        do {
            try model.completeCycleSetup(cycleLength: cycleLength, periodLength: periodLength,
                                         lastStart: lastStart, lastEnd: hasEnded ? lastEnd : nil)
        } catch {
            self.error = error.localizedDescription
        }
    }
}

/// Adds or edits one period record.
struct PeriodEditView: View {
    let model: MealModel
    let record: PeriodRecord

    @Environment(\.dismiss) private var dismiss
    @State private var start = Date.now
    @State private var hasEnded = false
    @State private var end = Date.now
    @State private var error: String?
    @State private var loaded = false

    private var isNew: Bool { !model.periods.contains { $0.id == record.id } }

    var body: some View {
        Form {
            DatePicker("開始日", selection: $start, in: ...Date.now, displayedComponents: .date)
            Toggle("已經結束", isOn: $hasEnded)
            if hasEnded {
                DatePicker("結束日", selection: $end, in: start...Date.now, displayedComponents: .date)
            }
            if let error {
                Text(error).foregroundStyle(.red)
            }
            if !isNew {
                Button("刪除這筆紀錄", role: .destructive) {
                    model.deletePeriod(id: record.id)
                    dismiss()
                }
            }
        }
        .navigationTitle(isNew ? "新增月經" : "編輯月經")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) { Button("儲存") { save() } }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            start = record.start
            // An open record being edited is usually being closed now: suggest today as the end.
            hasEnded = record.end != nil || !isNew
            end = record.end ?? max(record.start, Calendar.current.startOfDay(for: .now))
        }
        .onChange(of: start) { _, value in
            if end < value { end = value }
        }
    }

    private func save() {
        error = nil
        let updated = PeriodRecord(id: record.id, start: start, end: hasEnded ? end : nil)
        do {
            try model.savePeriod(updated)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}
