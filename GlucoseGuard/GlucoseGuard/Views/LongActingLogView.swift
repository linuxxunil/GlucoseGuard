import SwiftUI
import GlucoseCore

/// Daily long-acting log with a suggestion that defaults to "keep the same dose".
struct LongActingLogView: View {
    @Bindable var model: MealModel

    @State private var unitsText = ""
    @State private var userEdited = false
    @State private var time = Date()
    @State private var message: String?
    @AppStorage("longacting.reminder.enabled") private var reminderEnabled = false
    @AppStorage("longacting.reminder.minutes") private var reminderMinutes = 7 * 60 + 30

    private var suggestion: LongActingSuggestion { model.longActingSuggestion() }

    var body: some View {
        NavigationStack {
            Form {
                suggestionSection
                logSection
                reminderSection
                historySection
            }
            .navigationTitle("長效")
            .task {
                await model.reloadHistory()
                autofill()
            }
            .onChange(of: suggestion.units) { _, _ in autofill() }
            .onChange(of: reminderEnabled) { _, enabled in updateReminder(enabled: enabled) }
            .onChange(of: reminderMinutes) { _, _ in
                if reminderEnabled { updateReminder(enabled: true) }
            }
        }
    }

    // MARK: - Sections

    private var suggestionSection: some View {
        let s = suggestion
        return Section("今天的建議") {
            if let units = s.units {
                HStack(alignment: .firstTextBaseline) {
                    Text(formatUnits(units)).font(.system(size: 40, weight: .bold, design: .rounded))
                    Text("單位").foregroundStyle(.secondary)
                    Spacer()
                    Text(actionText(s.action)).foregroundStyle(.secondary)
                }
            }
            if let plan = s.cyclePlan {
                Label(planTitle(plan), systemImage: "calendar.circle").font(.subheadline)
                if let baseline = plan.baselineDose {
                    Text("基準劑量 \(formatUnits(baseline)) 單位（加量前最後一次紀錄）")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            Text(s.message).font(.subheadline)
            if !s.recentFastingMeans.isEmpty {
                Text("近 \(s.recentFastingMeans.count) 天空腹平均："
                     + s.recentFastingMeans.map { model.probe.unit.format($0) }.joined(separator: "、")
                     + " \(model.probe.unit.label)")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if s.discussWithTeam {
                Label("建議與醫療團隊討論", systemImage: "person.2").font(.footnote)
            }
            Text(MedicalNote.text).font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var logSection: some View {
        Section {
            DatePicker("時間", selection: $time, in: ...Date.now)
            HStack {
                Text("實際施打（單位）")
                Spacer()
                TextField("0", text: Binding(
                    get: { unitsText },
                    set: {
                        unitsText = $0
                        userEdited = true
                    }))
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
            }
            if let message {
                Text(message).foregroundStyle(.red)
            }
            Button("記錄", action: save)
        } header: {
            Text("記錄今天的長效")
        } footer: {
            Text("同一天再記一次會取代先前的紀錄。")
        }
    }

    private var reminderSection: some View {
        Section {
            Toggle("每天提醒我記錄", isOn: $reminderEnabled)
            if reminderEnabled {
                DatePicker("提醒時間", selection: reminderTime, displayedComponents: .hourAndMinute)
            }
        } footer: {
            Text("沒有記錄的日子不會有任何警告。")
        }
    }

    private var historySection: some View {
        Section("最近紀錄") {
            if model.longActingEntries.isEmpty {
                Text("還沒有紀錄").foregroundStyle(.secondary)
            }
            ForEach(model.longActingEntries.prefix(14)) { entry in
                HStack {
                    Text(entry.time.formatted(date: .abbreviated, time: .shortened))
                    Spacer()
                    Text("\(formatUnits(entry.units)) 單位")
                    if let suggested = entry.suggestedUnits, suggested != entry.units {
                        Text("（建議 \(formatUnits(suggested))）").font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    // MARK: - Actions

    private func autofill() {
        guard !userEdited else { return }
        unitsText = suggestion.units.map(formatUnits) ?? ""
    }

    private func save() {
        message = nil
        guard let units = parseNumber(unitsText), units > 0 else {
            message = "請輸入大於 0 的單位數。"
            return
        }
        if model.addLongActing(units: units, time: time, suggestedUnits: suggestion.units) {
            userEdited = false
            time = Date()
        }
    }

    private func updateReminder(enabled: Bool) {
        if enabled {
            Task {
                let ok = await LongActingReminder.enable(hour: reminderMinutes / 60, minute: reminderMinutes % 60)
                if !ok {
                    reminderEnabled = false
                    message = "沒有允許通知，請到「設定」開啟後再試。"
                }
            }
        } else {
            LongActingReminder.disable()
        }
    }

    private var reminderTime: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(bySettingHour: reminderMinutes / 60, minute: reminderMinutes % 60,
                                      second: 0, of: Date()) ?? Date()
            },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                reminderMinutes = (parts.hour ?? 7) * 60 + (parts.minute ?? 30)
            })
    }

    private func planTitle(_ plan: CyclePlanDay) -> String {
        switch plan.state {
        case .notActive: return "週期計畫：今天不在計畫期間"
        case .needsBaseline: return "週期計畫：需要加量前的劑量紀錄"
        case .increase(let day): return "週期計畫：加量第 \(day) 天"
        case .backToBaseline: return "週期計畫：已回到基準"
        case .periodStarted: return "週期計畫：月經已開始，回到基準"
        case .cancelled(let reason):
            switch reason {
            case .overnightLow: return "週期計畫已取消：夜間低血糖"
            case .fastingLow: return "週期計畫已取消：空腹偏低"
            case .illness: return "週期計畫已取消：生病"
            }
        }
    }

    private func actionText(_ action: LongActingAction) -> String {
        switch action {
        case .maintain: return "維持"
        case .increase: return "小幅增加"
        case .decrease: return "小幅減少"
        }
    }
}
