import SwiftUI
import GlucoseCore

/// How many usable records each meal type has. Only counts up; missed days never reduce it.
struct DataProgressView: View {
    let model: MealModel

    var body: some View {
        List {
            Section {
                ForEach(model.progress, id: \.mealType) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(item.mealType.displayName)
                            Spacer()
                            Text("\(item.usableCount) / \(item.needed)").foregroundStyle(.secondary)
                        }
                        ProgressView(value: Double(min(item.usableCount, item.needed)), total: Double(item.needed))
                        Text(item.isUnlocked
                             ? "已累積足夠，之後可以提供更貼近你的建議。"
                             : "還差 \(item.remaining) 筆可用紀錄")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            } footer: {
                Text("可用紀錄需要有單位、碳水與餐前血糖，且前後 3 小時沒有其他進食，也沒有你標記的運動或生病。漏記不會減少數字。")
            }
        }
        .navigationTitle("資料累積進度")
        .navigationBarTitleDisplayMode(.inline)
    }
}
