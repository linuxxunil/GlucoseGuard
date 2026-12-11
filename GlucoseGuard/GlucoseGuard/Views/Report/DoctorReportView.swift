import SwiftUI
import PDFKit
import GlucoseCore

/// Builds the report for the medical team: choose a period, optionally a name for the cover,
/// preview the PDF and share it. The name lives only in this screen and is never saved.
struct DoctorReportView: View {
    let model: MealModel

    @State private var days = DoctorReportBuilder.defaultDays
    @State private var name = ""
    @State private var isBuilding = false
    @State private var fileURL: URL?
    @State private var error: String?

    var body: some View {
        Form {
            Section {
                Picker("期間", selection: $days) {
                    ForEach(DoctorReportBuilder.periodChoices, id: \.self) { Text("最近 \($0) 天").tag($0) }
                }
                .pickerStyle(.segmented)
                TextField("封面名稱（選填，不會儲存）", text: $name)
                Button(isBuilding ? "產生中…" : "產生報告") { build() }
                    .disabled(isBuilding)
                if isBuilding {
                    ProgressView("正在整理血糖與紀錄…")
                }
                if let error {
                    Text(error).foregroundStyle(.red)
                }
            } footer: {
                Text("報告在手機上產生，不會上傳。內容不含照片、位置或帳號資訊。期間是今天以前的完整日期。")
            }

            if let fileURL {
                Section {
                    ShareLink(item: fileURL) {
                        Label("分享或列印 PDF", systemImage: "square.and.arrow.up")
                    }
                    PDFPreview(url: fileURL)
                        .frame(height: 520)
                        .listRowInsets(EdgeInsets())
                } header: {
                    Text("預覽")
                }
            }

            Section { Text(MedicalNote.text).font(.footnote).foregroundStyle(.secondary) }
        }
        .navigationTitle("給醫療團隊的報告")
        .onChange(of: days) { _, _ in fileURL = nil }
    }

    private func build() {
        error = nil
        fileURL = nil
        isBuilding = true
        Task {
            defer { isBuilding = false }
            let report = await model.doctorReport(days: days)
            let document = ReportDocument(report: report, unit: model.probe.unit, name: name)
            do {
                fileURL = try ReportPDFRenderer.render(document)
            } catch {
                self.error = error.localizedDescription
            }
        }
    }
}

private struct PDFPreview: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document?.documentURL != url {
            view.document = PDFDocument(url: url)
        }
    }
}
