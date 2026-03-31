//
//  AppDatabase+ImuChartQueries.swift
//  Bounce Companion
//
//  Created by Moose  on 24.03.26.
//

import Foundation
import GRDB

struct ImuChartRow: FetchableRecord, Decodable {
    let recordingId: Int64
    let trialId: Int64
    let trialName: String?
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

    let gyroBiasX: Double?
    let gyroBiasY: Double?
    let gyroBiasZ: Double?
}

extension AppDatabase {
    func fetchChartRows(trialId: Int64) async throws -> [ImuChartRow] {
        try await dbWriter.read { db in
            try ImuChartRow.fetchAll(
                db,
                sql: """
                SELECT
                    r.id AS recordingId,
                    t.id AS trialId,
                    t.name AS trialName,
                    s.ts_us AS tsUs,
                    s.ax AS ax,
                    s.ay AS ay,
                    s.az AS az,
                    s.gx AS gx,
                    s.gy AS gy,
                    s.gz AS gz,
                    r.accScale AS accScale,
                    r.gyroScale AS gyroScale,
                    r.odrHz AS odrHz,
                    sc.gyroBiasX AS gyroBiasX,
                    sc.gyroBiasY AS gyroBiasY,
                    sc.gyroBiasZ AS gyroBiasZ
                FROM trial t
                JOIN imu_recording r ON r.trialId = t.id
                JOIN imu_sample s ON s.recordingId = r.id
                LEFT JOIN sessionCalibration sc ON sc.sessionId = t.sessionId
                WHERE t.id = ?
                ORDER BY s.ts_us
                """,
                arguments: [trialId]
            )
        }
    }
}
/*
extension AppDatabase {
    func fetchChartRows(recordingId: Int64) async throws -> [ImuChartRow] {
        try await dbWriter.read { db in
            try ImuChartRow.fetchAll(
                db,
                /*sql: """
                SELECT
                    r.id AS recordingId,
                    t.id AS trialId,
                    t.name AS trialName,
                    s.ts_us AS tsUs,
                    s.ax AS ax,
                    s.ay AS ay,
                    s.az AS az,
                    s.gx AS gx,
                    s.gy AS gy,
                    s.gz AS gz,
                    r.accScale AS accScale,
                    r.gyroScale AS gyroScale,
                    r.odrHz AS odrHz,
                    sc.gyroBiasX AS gyroBiasX,
                    sc.gyroBiasY AS gyroBiasY,
                    sc.gyroBiasZ AS gyroBiasZ
                FROM imu_sample s
                JOIN imu_recording r ON r.id = s.recordingId
                JOIN trial t ON t.id = r.trialId
                LEFT JOIN sessionCalibration sc ON sc.sessionId = t.sessionId
                WHERE s.recordingId = ?
                ORDER BY s.ts_us
                """,
                arguments: [recordingId]*/
                sql: """
                                SELECT
                                    ? AS recordingId,
                                    0 AS trialId,
                                    NULL AS trialName,
                                    s.ts_us AS tsUs,
                                    s.ax AS ax,
                                    s.ay AS ay,
                                    s.az AS az,
                                    s.gx AS gx,
                                    s.gy AS gy,
                                    s.gz AS gz,
                                    NULL AS accScale,
                                    NULL AS gyroScale,
                                    NULL AS odrHz,
                                    NULL AS gyroBiasX,
                                    NULL AS gyroBiasY,
                                    NULL AS gyroBiasZ
                                FROM imu_sample s
                                WHERE s.recordingId = ?
                                ORDER BY s.ts_us
                                """,
                                arguments: [recordingId, recordingId]
            )
        }
    }
}
*/
