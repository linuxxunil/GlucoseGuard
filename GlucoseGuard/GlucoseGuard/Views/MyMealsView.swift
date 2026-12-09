import SwiftUI
import GlucoseCore

/// Saved meals that can be reused. Tapping one fills in its carbs.
struct MyMealsView: View {
    let model: MealModel
    let onSelect: (MyMeal) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if model.myMeals.isEmpty {
                    ContentUnavailableView("還沒有我的餐點", systemImage: "fork.knife",
                                           description: Text("記錄一餐時打開「存成我的餐點」，之後就能一點帶入。"))
                }
                ForEach(model.myMeals) { meal in
                    Button {
                        onSelect(meal)
                        dismiss()
                    } label: {
                        HStack {
                            if let file = meal.photoFile, let thumb = model.photos.thumbnail(file) {
                                Image(uiImage: thumb)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 44, height: 44)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            VStack(alignment: .leading) {
                                Text(meal.name).foregroundStyle(.primary)
                                Text("\(formatUnits(meal.carbs)) g").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .onDelete { offsets in
                    let ids = offsets.map { model.myMeals[$0].id }
                    ids.forEach { model.deleteMyMeal(id: $0) }
                }
            }
            .navigationTitle("我的餐點")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("關閉") { dismiss() } } }
        }
    }
}
