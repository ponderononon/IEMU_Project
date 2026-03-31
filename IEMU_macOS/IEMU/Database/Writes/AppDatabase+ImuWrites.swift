//
//  AppDatabase+ImuWrites.swift
//  Bounce Companion
//
//  Created by Moose  on 08.03.26.
//

import Foundation
import GRDB

extension AppDatabase {

    /* ======== CREATE ======== */
    /// Creates imu_recording row and returns recordingId.
    func createImuRecording(
        trialId: Int64,
        sensorId: String,
        startSeq: Int64 = 0,
        creationDate: Date = Date()
    ) async throws -> Int64 {
        try await dbWriter.write { db in
            var r = ImuRecording(
                id: nil,
                creationDate: creationDate,
                trialId: trialId,
                sensorId: sensorId,
                startSeq: startSeq,
                endSeq: nil,
                endDate: nil,
                sampleCount: 0,
                minTsUs: nil,
                maxTsUs: nil,
                odrHz: nil,
                accRangeG: nil,
                accScale: nil,
                gyroRangeDps: nil,
                gyroScale: nil
            )
            try r.insert(db)
            return r.id!
        }
    }

    /* ======== UPDATE ======== */
    /// Finishes imu_recording by setting endSeq (if provided).
    func finishImuRecording(recordingId: Int64,
                            endSeq: Int64?,
                            endDate: Date,
                            sampleCount: Int,
                            minTsUs: Int64?,
                            maxTsUs: Int64?,
                            odrHz: Int? = nil,
                            accRangeG: Int? = nil,
                            accScale: Double? = nil,
                            gyroRangeDps: Int? = nil,
                            gyroScale: Double? = nil
    ) async throws {
        try await dbWriter.write { db in
            guard var r = try ImuRecording.fetchOne(db, key: recordingId) else { return }
            r.endSeq = endSeq
            r.endDate = endDate
            r.sampleCount = sampleCount
            r.minTsUs = minTsUs
            r.maxTsUs = maxTsUs
            r.odrHz = odrHz
            r.accRangeG = accRangeG
            r.accScale = accScale
            r.gyroRangeDps = gyroRangeDps
            r.gyroScale = gyroScale
            try r.update(db)
        }
    }

    /* ======== INSERT ======== */
    /// Fast-ish batch insert with dedupe behavior (uses UNIQUE index).
    /// Uses INSERT OR IGNORE so reconnect/retry duplicates won't crash.
    func insertImuSamples(_ batch: [ImuSampleRow]) async throws {
        guard !batch.isEmpty else { return }

        try await dbWriter.write { db in
                    let sql = """
                    INSERT OR IGNORE INTO imu_sample
                    (recordingId, seq, ts_us, ax, ay, az, gx, gy, gz)
                    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
                    """
                    let stmt = try db.makeStatement(sql: sql)

                    for s in batch {
                        try stmt.execute(arguments: [
                            s.recordingId, s.seq, s.ts_us,
                            s.ax, s.ay, s.az,
                            s.gx, s.gy, s.gz
                        ])
                    }
                }
    }
}
