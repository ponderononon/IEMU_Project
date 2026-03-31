//
//  AppDatabase+SessionCalibrationQueries.swift
//  Bounce Companion
//
//  Created by Moose  on 23.03.26.
//

import Foundation
import GRDB

struct GyroBias: Sendable, Equatable {
    let x: Double
    let y: Double
    let z: Double
}

extension AppDatabase {
    func computeAverageGyroBias(forTrialId trialId: Int64) async throws -> GyroBias {
        try await dbWriter.read { db in
            guard
                let row = try Row.fetchOne(
                    db,
                    sql: """
                    SELECT
                        AVG(s.gx) AS avgX,
                        AVG(s.gy) AS avgY,
                        AVG(s.gz) AS avgZ,
                        COUNT(*)  AS sampleCount
                    FROM imu_sample s
                    INNER JOIN imu_recording r ON r.id = s.recordingId
                    WHERE r.trialId = ?
                    """,
                    arguments: [trialId]
                )
            else {
                throw DatabaseError(message: "No gyro samples found for trial \(trialId)")
            }

            let sampleCount: Int64 = row["sampleCount"]
            guard sampleCount > 0 else {
                throw DatabaseError(message: "No gyro samples found for trial \(trialId)")
            }

            let avgX: Double = row["avgX"]
            let avgY: Double = row["avgY"]
            let avgZ: Double = row["avgZ"]

            return GyroBias(x: avgX, y: avgY, z: avgZ)
        }
    }

    func sessionCalibration(forTrialId trialId: Int64) async throws -> SessionCalibration {
        try await dbWriter.read { db in
            guard let calibration = try SessionCalibration.fetchOne(
                db,
                sql: """
                SELECT sc.*
                FROM trial t
                INNER JOIN sessionCalibration sc ON sc.sessionId = t.sessionId
                WHERE t.id = ?
                LIMIT 1
                """,
                arguments: [trialId]
            ) else {
                throw DatabaseError(message: "No session calibration found for trial \(trialId)")
            }

            return calibration
        }
    }
    
        func debugSessionCalibration(forSessionId sessionId: Int64) async throws -> SessionCalibration? {
            try await dbWriter.read { db in
                try SessionCalibration
                    .filter(SessionCalibration.Columns.sessionId == sessionId)
                    .fetchOne(db)
            }
        }
    
}
