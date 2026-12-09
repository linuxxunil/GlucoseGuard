import SwiftUI
import UIKit
import PhotosUI
import GlucoseCore

/// Records one meal: photo, carbs, a dose suggestion and the units actually injected.
/// The minimum record is units + time; everything else is optional.
struct MealCaptureView: View {
    @Bindable var model: MealModel
    let startWithCamera: Bool
    /// Set when filling in a meal after the fact; shows a time picker.
    let initialTime: Date?

    @Environment(\.dismiss) private var dismiss

    @State private var image: UIImage?
    @State private var showCamera = false
    @State private var libraryItem: PhotosPickerItem?
    @State private var time = Date()
    @State private var mealType: MealType = .other
    @State private var carbsText = ""
    @State private var unitsText = ""
    @State private var userEditedUnits = false
    @State private var note = ""
    @State private var flags: Set<MealFlag> = []
    @State private var saveAsMyMeal = false
    @State private var myMealName = ""
    @State private var showManual = false
    @State private var showMyMeals = false
    @State private var errorMessage: String?
    @State private var pendingIssues: [DoseIssue] = []
    @State private var showIssueAlert = false
    @State private var stampDate: Date?
    @State private var didSetup = false

    private var isBackfill: Bool { initialTime != nil }
    private var effectiveTime: Date { isBackfill ? time : Date.now }
    private var carbsValue: Double? { parseNumber(carbsText) }
    private var unitsValue: Double? { parseNumber(unitsText) }
    private var suggestion: DoseSuggestion {
        model.suggestion(carbs: carbsValue, mealType: mealType, at: effectiveTime)
    }
    private var suggestionUnits: Double? { suggestion.units }

    var body: some View {
        NavigationStack {
            Form {
                photoSection
                glucoseSection
                mealSection
                Section("建議") {
                    SuggestionView(suggestion: suggestion) { units in
                        unitsText = formatUnits(units)
                        userEditedUnits = true
                    }
                }
                unitsSection
                extraSection
                if let errorMessage {
                    Section { Text(errorMessage).foregroundStyle(.red) }
                }
            }
            .navigationTitle("這一餐")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("完成", action: save) }
            }
        }
        .overlay {
            if let stampDate {
                StampView(date: stampDate) { dismiss() }
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker(
                onImage: { picked in
                    image = picked
                    showCamera = false
                },
                onCancel: { showCamera = false }
            )
            .ignoresSafeArea()
        }
        .sheet(isPresented: $showManual) {
            ManualGlucoseView(unit: model.probe.unit, notice: nil) { model.probe.saveManual($0) }
        }
        .sheet(isPresented: $showMyMeals) {
            MyMealsView(model: model) { meal in
                carbsText = formatUnits(meal.carbs)
                if note.isEmpty { note = meal.name }
            }
        }
        .alert("確認施打量", isPresented: $showIssueAlert) {
            Button("仍要記錄") { commit() }
            Button("返回修改", role: .cancel) {}
        } message: {
            Text(pendingIssues.map(\.message).joined(separator: "\n"))
        }
        .onAppear(perform: setup)
        .onChange(of: libraryItem) { _, item in loadFromLibrary(item) }
        .onChange(of: suggestionUnits) { _, new in autofill(new) }
    }

    // MARK: - Sections

    private var photoSection: some View {
        Section {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(maxWidth: .infinity)
                    .frame(height: 200)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .listRowInsets(EdgeInsets())
                if CameraPicker.isAvailable {
                    Button("重拍") { showCamera = true }
                }
            } else if CameraPicker.isAvailable {
                Button {
                    showCamera = true
                } label: {
                    Label("拍下這一餐", systemImage: "camera")
                }
            }
            PhotosPicker(selection: $libraryItem, matching: .images) {
                Label("從相簿選照片", systemImage: "photo")
            }
        } footer: {
            Text("照片只存在這支手機，不會上傳。沒有照片也可以記錄。")
        }
    }

    private var glucoseSection: some View {
        Section("餐前血糖") {
            if let g = model.preMealGlucose(at: effectiveTime) {
                let unit = model.probe.unit
                HStack {
                    Text("\(unit.format(g.mgdl)) \(unit.label)" + (g.trend.map { " \($0.arrow)" } ?? ""))
                        .font(.title3.bold())
                    Spacer()
                    Text("\(max(0, Int(effectiveTime.timeIntervalSince(g.measuredAt) / 60))) 分鐘前")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if !g.wasFresh && !isBackfill {
                    Text("這筆血糖資料已過舊，建議先更新。").font(.footnote).foregroundStyle(.orange)
                    Button("打開安耐糖更新") { Task { _ = await model.probe.openCGMApp() } }
                    Button("手動輸入血糖") { showManual = true }
                }
            } else {
                Text("目前沒有血糖資料").foregroundStyle(.secondary)
                if !isBackfill {
                    Button("打開安耐糖更新") { Task { _ = await model.probe.openCGMApp() } }
                    Button("手動輸入血糖") { showManual = true }
                }
            }
        }
    }

    private var mealSection: some View {
        Section("這一餐") {
            if isBackfill {
                DatePicker("時間", selection: $time, in: ...Date.now)
            }
            Picker("餐別", selection: $mealType) {
                ForEach(MealType.allCases, id: \.self) { Text($0.displayName).tag($0) }
            }
            HStack {
                Text("碳水（g）")
                Spacer()
                TextField("例如 55", text: $carbsText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
            }
            if !model.myMeals.isEmpty {
                Button("從我的餐點選") { showMyMeals = true }
            }
        }
    }

    private var unitsSection: some View {
        Section {
            HStack {
                Text("實際施打（單位）")
                Spacer()
                TextField("0", text: Binding(
                    get: { unitsText },
                    set: {
                        unitsText = $0
                        userEditedUnits = true
                    }
                ))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
            }
            if let suggested = suggestion.units, let actual = unitsValue, actual != suggested {
                Text("與建議的 \(formatUnits(suggested)) 單位不同，兩個數字都會記錄。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } footer: {
            Text("請填實際打的量，這才是之後學習的依據。")
        }
    }

    private var extraSection: some View {
        Section("補充（選填）") {
            TextField("備註，例如吃了什麼", text: $note)
            ForEach(MealFlag.allCases, id: \.self) { flag in
                Toggle("這餐前後有\(flag.displayName)", isOn: Binding(
                    get: { flags.contains(flag) },
                    set: { isOn in
                        if isOn { flags.insert(flag) } else { flags.remove(flag) }
                    }
                ))
            }
            if carbsValue != nil {
                Toggle("存成我的餐點", isOn: $saveAsMyMeal)
                if saveAsMyMeal {
                    TextField("餐點名稱", text: $myMealName)
                }
            }
        }
    }

    // MARK: - Actions

    private func setup() {
        guard !didSetup else { return }
        didSetup = true
        if let initialTime { time = initialTime }
        mealType = MealTypeResolver().resolve(effectiveTime)
        autofill(suggestion.units)
        if startWithCamera && CameraPicker.isAvailable { showCamera = true }
    }

    /// Fills the units field with the suggestion until the user types their own number.
    private func autofill(_ units: Double?) {
        guard !userEditedUnits else { return }
        unitsText = units.map(formatUnits) ?? ""
    }

    private func loadFromLibrary(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            if let data = try? await item.loadTransferable(type: Data.self), let picked = UIImage(data: data) {
                image = picked
            }
        }
    }

    private func save() {
        errorMessage = nil
        if !carbsText.trimmingCharacters(in: .whitespaces).isEmpty, carbsValue == nil {
            errorMessage = "碳水請輸入數字。"
            return
        }
        if let carbs = carbsValue, carbs < 0 || carbs > 500 {
            errorMessage = "碳水請輸入 0 到 500 之間的數字。"
            return
        }
        guard let units = unitsValue else {
            errorMessage = MealRecordError.missingUnits.message
            return
        }
        let issues = DoseValidator(settings: model.settings).issues(for: units)
        if let blocking = issues.first(where: { $0.isBlocking }) {
            errorMessage = blocking.message
            return
        }
        if issues.isEmpty {
            commit()
        } else {
            pendingIssues = issues
            showIssueAlert = true
        }
    }

    private func commit() {
        guard let units = unitsValue else { return }
        let when = effectiveTime
        do {
            let record = try model.addMeal(
                time: when, units: units, suggestedUnits: suggestion.units, carbs: carbsValue,
                mealType: mealType, note: note, image: image, flags: flags,
                glucose: model.preMealGlucose(at: when))
            let name = myMealName.trimmingCharacters(in: .whitespaces)
            if saveAsMyMeal, let carbs = carbsValue, !name.isEmpty {
                model.addMyMeal(name: name, carbs: carbs, photoFile: record.photoFile)
            }
            stampDate = when
        } catch let error as MealRecordError {
            errorMessage = error.message
        } catch {
            errorMessage = "儲存失敗：\(error.localizedDescription)"
        }
    }
}
