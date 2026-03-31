//
//  CsvExportService.swift
//  Bounce Companion
//
//  Created by Moose  on 14.03.26.
//

import Foundation

final class CsvExportService {
    func makeCsv(from rows: [ImuCsvRow]) -> String {
        var lines: [String] = []

        lines.append([
            "participant_id",
            "participant_name",
            "trial_name",
            "ts_us",
            "ax_g",
            "ay_g",
            "az_g",
            "gx_dps",
            "gy_dps",
            "gz_dps",
            "ax_lin_g",
            "ay_lin_g",
            "az_lin_g",
            "roll_deg",
            "pitch_deg",
            "yaw_deg"
        ].joined(separator: ","))

        for row in rows {
            lines.append([
                csvField(String(row.participantId)),
                csvField(row.participantName),
                csvField(row.trialName ?? ""),
                csvField(String(row.tUsRelative)),
                csvField(format6(row.axG)),
                csvField(format6(row.ayG)),
                csvField(format6(row.azG)),
                csvField(format6(row.gxDps)),
                csvField(format6(row.gyDps)),
                csvField(format6(row.gzDps)),
                csvField(format6(row.axLinG)),
                csvField(format6(row.ayLinG)),
                csvField(format6(row.azLinG)),
                csvField(format6(row.rollDeg)),
                csvField(format6(row.pitchDeg)),
                csvField(format6(row.yawDeg))
            ].joined(separator: ","))
        }

        return lines.joined(separator: "\n")
    }
    
    private func format6(_ value: Double) -> String {
            String(format: "%.6f", value)
        }

    private func csvField(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        } else {
            return value
        }
    }
}

extension CsvExportService {
    func writeCsv(_ csv: String, fileName: String = "imu_export.csv") throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName)
        try csv.write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}

import SwiftUI
import UniformTypeIdentifiers

struct CSVDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }

    var text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
              let text = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.text = text
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let data = Data(text.utf8)
        return .init(regularFileWithContents: data)
    }
}
