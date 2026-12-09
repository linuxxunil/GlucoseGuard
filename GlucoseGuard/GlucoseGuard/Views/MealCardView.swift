import SwiftUI
import UIKit
import GlucoseCore

/// The card shown for one meal: photo, time, glucose, carbs and units.
struct MealCardView: View {
    let meal: MealRecord
    let photo: UIImage?
    let unit: GlucoseUnit

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let photo {
                Image(uiImage: photo)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 200)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            HStack {
                Text(meal.mealType.displayName).font(.headline)
                Spacer()
                Text(meal.time.formatted(date: .abbreviated, time: .shortened))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 16) {
                Label(meal.carbs.map { "\(format($0)) g" } ?? "未記碳水", systemImage: "fork.knife")
                Label("\(format(meal.units)) 單位", systemImage: "syringe")
            }
            .font(.subheadline)
            if let pre = meal.preGlucose {
                Text("餐前 \(unit.format(pre.mgdl)) \(unit.label)" + (pre.trend.map { " \($0.arrow)" } ?? ""))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if !meal.note.isEmpty {
                Text(meal.note).font(.footnote)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    private func format(_ value: Double) -> String {
        value == value.rounded() ? String(format: "%.0f", value) : String(format: "%g", value)
    }
}

/// A short "stamp" shown after saving a meal. It lasts about a second and a tap dismisses it.
struct StampView: View {
    let date: Date
    let onFinish: () -> Void

    @State private var appeared = false

    var body: some View {
        ZStack {
            Color.black.opacity(appeared ? 0.15 : 0).ignoresSafeArea()
            VStack(spacing: 4) {
                Text("已記錄").font(.title2.bold())
                Text(date.formatted(date: .abbreviated, time: .shortened)).font(.footnote)
            }
            .foregroundStyle(.tint)
            .padding(.horizontal, 28)
            .padding(.vertical, 18)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.accentColor, lineWidth: 3))
            .rotationEffect(.degrees(-6))
            .scaleEffect(appeared ? 1 : 1.6)
            .opacity(appeared ? 1 : 0)
        }
        .contentShape(Rectangle())
        .onTapGesture { onFinish() }
        .onAppear {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.6)) { appeared = true }
            let generator = UINotificationFeedbackGenerator()
            generator.notificationOccurred(.success)
            Task {
                try? await Task.sleep(for: .seconds(1.0))
                onFinish()
            }
        }
    }
}
