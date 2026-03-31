//
//  AppDatabase+SessionCalibrationWrites.swift
//  Bounce Companion
//
//  Created by Moose  on 22.03.26.
//
import Foundation
import GRDB

extension AppDatabase {
    func createSessionCalibration(
        sessionId: Int64,
        sourceTrialId: Int64,
        gyroBiasX: Double,
        gyroBiasY: Double,
        gyroBiasZ: Double
    ) async throws -> Int64 {
        try await dbWriter.write { db in
            var calibration = SessionCalibration(
                sessionId: sessionId,
                sourceTrialId: sourceTrialId,
                creationDate: Date(),
                gyroBiasX: gyroBiasX,
                gyroBiasY: gyroBiasY,
                gyroBiasZ: gyroBiasZ
            )
            try calibration.insert(db)
            return calibration.id ?? 0
        }
    }
}
