import SwiftUI
import GlucoseCore

/// Renders report pages into a vector PDF (text stays selectable) in the temporary directory.
/// Nothing is sent anywhere; the file is only shared when the user taps the share button.
@MainActor
enum ReportPDFRenderer {
    enum RenderError: LocalizedError {
        case cannotCreateFile
        var errorDescription: String? { "無法建立 PDF 檔案。" }
    }

    static func render(_ document: ReportDocument) throws -> URL {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMMdd"
        let first = formatter.string(from: document.report.start)
        let last = formatter.string(from: document.report.end.addingTimeInterval(-1))
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("糖心報告_\(first)_\(last).pdf")
        try? FileManager.default.removeItem(at: url)

        var box = CGRect(x: 0, y: 0, width: ReportPageSize.width, height: ReportPageSize.height)
        guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else { throw RenderError.cannotCreateFile }
        for page in document.pageViews {
            let renderer = ImageRenderer(content: page)
            renderer.proposedSize = ProposedViewSize(width: ReportPageSize.width, height: ReportPageSize.height)
            renderer.render { _, draw in
                context.beginPDFPage(nil)
                draw(context)
                context.endPDFPage()
            }
        }
        context.closePDF()
        return url
    }
}
