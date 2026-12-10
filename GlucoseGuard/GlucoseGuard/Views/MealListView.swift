import SwiftUI
import GlucoseCore

/// All meals by day, with possible missed meals and a link to data progress.
struct MealListView: View {
    let model: MealModel
    let onCapture: (CaptureRequest) -> Void

    private struct DayGroup: Identifiable {
        let day: Date
        let meals: [MealRecord]
        var id: Date { day }
    }

    private var days: [DayGroup] {
        let grouped = Dictionary(grouping: model.meals) { Calendar.current.startOfDay(for: $0.time) }
        return grouped.keys.sorted(by: >).map { DayGroup(day: $0, meals: grouped[$0] ?? []) }
    }

    var body: some View {
        NavigationStack {
            List {
                if let notice = model.loadNotice {
                    Section { Text(notice).foregroundStyle(.orange) }
                }
                if let error = model.saveError {
                    Section { Text(error).foregroundStyle(.red) }
                }
                let events = model.pendingEvents
                if !events.isEmpty {
                    Section("可能漏記的一餐") {
                        ForEach(events) { event in
                            PossibleMealCardView(
                                event: event,
                                onFill: { onCapture(CaptureRequest(startWithCamera: false, time: event.time)) },
                                onDismiss: { model.dismiss(event) })
                        }
                    }
                }
                Section {
                    NavigationLink {
                        DataProgressView(model: model)
                    } label: {
                        Label("資料累積進度", systemImage: "chart.bar")
                    }
                    NavigationLink {
                        ContextInsightsView(model: model)
                    } label: {
                        Label("情境比較（週期與氣溫）", systemImage: "thermometer.medium")
                    }
                }
                if model.meals.isEmpty {
                    Section {
                        ContentUnavailableView("還沒有餐點紀錄", systemImage: "camera",
                                               description: Text("點右上角的相機，拍下第一餐。"))
                    }
                }
                ForEach(days) { group in
                    Section(group.day.formatted(date: .complete, time: .omitted)) {
                        ForEach(group.meals) { meal in
                            NavigationLink {
                                MealDetailView(model: model, mealID: meal.id)
                            } label: {
                                MealRow(model: model, meal: meal)
                            }
                        }
                    }
                }
            }
            .navigationTitle("餐點")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        onCapture(CaptureRequest(startWithCamera: true, time: nil))
                    } label: {
                        Image(systemName: "camera")
                    }
                }
                ToolbarItem(placement: .secondaryAction) {
                    Button("不拍照，直接記錄") {
                        onCapture(CaptureRequest(startWithCamera: false, time: nil))
                    }
                }
            }
            .task { await model.reloadHistory() }
            .refreshable { await model.reloadHistory() }
        }
    }
}

private struct MealRow: View {
    let model: MealModel
    let meal: MealRecord

    var body: some View {
        HStack(spacing: 12) {
            thumbnail
            VStack(alignment: .leading, spacing: 3) {
                Text("\(meal.time.formatted(date: .omitted, time: .shortened)) \(meal.mealType.displayName)")
                    .font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
                Text(qualityText).font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let file = meal.photoFile, let image = model.photos.thumbnail(file) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 52, height: 52)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        } else {
            Image(systemName: "fork.knife")
                .frame(width: 52, height: 52)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    private var detail: String {
        var parts: [String] = []
        parts.append(meal.carbs.map { "碳水 \(formatUnits($0)) g" } ?? "未記碳水")
        var dose = "打 \(formatUnits(meal.units)) 單位"
        if let suggested = meal.suggestedUnits, suggested != meal.units {
            dose += "（建議 \(formatUnits(suggested))）"
        }
        parts.append(dose)
        return parts.joined(separator: "・")
    }

    private var qualityText: String {
        let quality = model.quality(of: meal)
        if quality.usable { return "可用於累積資料" }
        return "未計入：" + quality.reasons.map(\.message).joined(separator: "、")
    }
}
