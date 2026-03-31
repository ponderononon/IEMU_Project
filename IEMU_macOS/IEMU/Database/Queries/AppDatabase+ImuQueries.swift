//
//  AppDatabase+IMUSamples.swift
//  Bounce Companion
//
//  Created by Moose  on 04.03.26.
//

import GRDB
import Foundation

extension AppDatabase {
    
    /* ======== OBSERVE ======== */
    func observeRecentSamples(
            limit: Int = 50,
            onError: @escaping (Error) -> Void,
            onChange: @escaping ([ImuSampleRow]) -> Void
        ) -> AnyDatabaseCancellable {

            let observation = ValueObservation.tracking { db in
                let rows = try ImuSampleRow
                    .order(Column("ts_us").desc)
                    .limit(limit)
                    .fetchAll(db)
                return Array(rows.reversed())
            }

            return observation.start(
                in: reader,
                scheduling: .async(onQueue: .main),
                onError: onError,
                onChange: onChange
            )
        }
    
    /* ======== FETCH ======== */
    /// Returns the most recent IMU samples for a given recording.
    func fetchLastImuSamples(recordingId: Int64, limit: Int = 50) async throws -> [ImuSampleRow] {
        try await dbWriter.read { db in
            try ImuSampleRow
                .filter(Column("recordingId") == recordingId)
                .order(Column("seq").desc)          // newest first by sequence
                .limit(limit)
                .fetchAll(db)
                .reversed()                         // optional: show oldest→newest in UI
        }
    }
    
    func fetchImuRecording(for trialId: Int64) async throws -> ImuRecording? {
        try await dbWriter.read { db in
            try ImuRecording.fetchOne(
                db,
                sql: """
                SELECT *
                FROM imu_recording
                WHERE trialId = ?
                LIMIT 1
                """,
                arguments: [trialId]
            )
        }
    }
}

/* EXPORT */
extension AppDatabase {
    func fetchImuExportRows(participantIDs: Set<Int64>) async throws -> [ImuExportRow] {
        guard !participantIDs.isEmpty else { print("empty participants"); return [] }
        
        return try await dbWriter.read { db in
                    let placeholders = Array(repeating: "?", count: participantIDs.count).joined(separator: ",")
                    let sql = """
                    SELECT
                        p.id AS participantId,
                        p.name AS participantName,
                        t.id AS trialId,
                        t.name AS trialName,
                        r.id AS recordingId,
                        t.sessionId AS sessionId,
                        t.kind AS trialKind,
                        r.accScale AS accScale,
                        r.gyroScale AS gyroScale,
                        r.odrHz AS odrHz,
                        s.ts_us AS tsUs,
                        s.ax AS ax,
                        s.ay AS ay,
                        s.az AS az,
                        s.gx AS gx,
                        s.gy AS gy,
                        s.gz AS gz,
                        sc.gyroBiasX AS gyroBiasX,
                        sc.gyroBiasY AS gyroBiasY,
                        sc.gyroBiasZ AS gyroBiasZ
                    FROM participant p
                    JOIN trial t ON t.participantId = p.id
                    JOIN imu_recording r ON r.trialId = t.id
                    JOIN imu_sample s ON s.recordingId = r.id
                    LEFT JOIN sessionCalibration sc ON sc.sessionId = t.sessionId
                    WHERE p.id IN (\(placeholders))
                         AND t.kind = '\(TrialKind.measurement.rawValue)'
                    ORDER BY p.id, t.id, s.ts_us
                    """
                    return try ImuExportRow.fetchAll(
                        db,
                        sql: sql,
                        arguments: StatementArguments(Array(participantIDs))
                    )
                }
    }
}

struct ImuExportRow: FetchableRecord, Decodable {
    let participantId: Int64
    let participantName: String
    let trialId: Int64
    let trialName: String?
    let sessionId: Int64?
    let trialKind: TrialKind
    let recordingId: Int64
    let tsUs: Int64
    
    let ax: Int16
    let ay: Int16
    let az: Int16
    
    let gx: Int16
    let gy: Int16
    let gz: Int16
    
    let accScale: Double?
    let gyroScale: Double?
    let odrHz: Int?

    let gyroBiasRawX: Double?
    let gyroBiasRawY: Double?
    let gyroBiasRawZ: Double?
}

struct ImuCsvRow {
    let participantId: Int64
    let participantName: String
    let trialName: String?
    let tUsRelative: Int64
    
    let axG: Double
    let ayG: Double
    let azG: Double
    
    let gxDps: Double
    let gyDps: Double
    let gzDps: Double
    
    let axLinG: Double
    let ayLinG: Double
    let azLinG: Double

    let rollDeg: Double
    let pitchDeg: Double
    let yawDeg: Double
}
