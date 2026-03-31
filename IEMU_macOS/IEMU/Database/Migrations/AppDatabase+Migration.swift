//
//  AppDatabase+Migration.swift
//  Bounce Companion
//
//  Created by Moose  on 03.02.26.
//

import Foundation
import GRDB

// MARK: - Migrator
extension AppDatabase {
    var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        
        #if DEBUG
        migrator.eraseDatabaseOnSchemaChange = false
        #endif

        /* initial: Participant + Trial */
        migrator.registerMigration("createParticipantAndTrial") { db in

            try db.create(table: "participant") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("creationDate", .datetime).notNull()
                t.column("modificationDate", .datetime).notNull()
                t.column("name", .text).notNull()
            }

            try db.create(table: "trial") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("creationDate", .datetime).notNull()
                t.column("name", .text).notNull()
                t.column("outcome", .text)
                t.column("participantId", .integer)
                    .indexed()
                    .references("participant", onDelete: .setNull)
            }
        }
        
        /* 2nd: IMU Recording and IMU Samples */
        migrator.registerMigration("createImuTables") { db in
            try db.create(table: "imu_recording") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("creationDate", .datetime).notNull()
                t.column("trialId", .integer).notNull()
                    .indexed()
                    .references("trial", onDelete: .cascade)
                t.column("sensorId", .text).notNull() // e.g. peripheral UUID string
                t.column("startSeq", .integer).notNull()
                t.column("endSeq", .integer) // filled on stop
            }
            
            try db.create(index: "imu_recording_unique_trial",
                              on: "imu_recording",
                              columns: ["trialId"],
                              unique: true)

            try db.create(table: "imu_sample") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("recordingId", .integer).notNull()
                    .indexed()
                    .references("imu_recording", onDelete: .cascade)

                t.column("seq", .integer).notNull().indexed()     // frame seq
                t.column("ts_us", .integer).notNull().indexed()   // per-sample timestamp (µs)

                t.column("ax", .integer).notNull()
                t.column("ay", .integer).notNull()
                t.column("az", .integer).notNull()
                t.column("gx", .integer).notNull()
                t.column("gy", .integer).notNull()
                t.column("gz", .integer).notNull()
            }

            // Uniqueness to prevent duplicates on reconnect/retry:
            try db.create(index: "imu_sample_unique",
                          on: "imu_sample",
                          columns: ["recordingId", "seq", "ts_us"],
                          unique: true)
        }
        
        /* 3rd: Remove the outcome from the trial */
        migrator.registerMigration("removeOutcomeFromTrial") { db in
            try db.alter(table: "trial") { t in
                t.drop(column: "outcome")
            }
        }
        
        /* 4th: change imu_recording to be easier queriable */
        migrator.registerMigration("addImuRecordingStats") { db in
            // 1) Add columns (safe: ALTER TABLE preserves data)
            try db.alter(table: "imu_recording") { t in
                t.add(column: "endDate", .datetime)                 // nullable
                t.add(column: "sampleCount", .integer).notNull().defaults(to: 0)
                t.add(column: "minTsUs", .integer)                  // nullable
                t.add(column: "maxTsUs", .integer)                  // nullable
                t.add(column: "odrHz", .integer)                      // nullable
                t.add(column: "accRangeG", .integer)             // ±2/4/8/16
                t.add(column: "accScale", .double)              // physical units per LSB
                t.add(column: "gyroRangeDps", .integer)                  // ±125/250/...
                t.add(column: "gyroScale", .integer)// nullable     // physical units per LSB
            }
            
            try db.execute(sql: """
                UPDATE imu_recording
                SET
                  sampleCount = (
                    SELECT COUNT(*) FROM imu_sample s
                    WHERE s.recordingId = imu_recording.id
                  ),
                  minTsUs = (
                    SELECT MIN(ts_us) FROM imu_sample s
                    WHERE s.recordingId = imu_recording.id
                  ),
                  maxTsUs = (
                    SELECT MAX(ts_us) FROM imu_sample s
                    WHERE s.recordingId = imu_recording.id
                  )
            """)
        }
        
        /* 5th: add session */
        migrator.registerMigration("createSession") { db in
            try db.create(table: "session") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("creationDate", .datetime).notNull()
                t.column("modificationDate", .datetime).notNull()
                t.column("name", .text)
            }
        }
        /* 5.1th: add kind to trial */
        migrator.registerMigration("addSessionAndKindToTrial") { db in
            try db.alter(table: "trial") { t in
                t.add(column: "sessionId", .integer)
                    .references("session", onDelete: .setNull)

                t.add(column: "kind", .text)
                    .notNull()
                    .defaults(to: TrialKind.measurement.rawValue)
            }
        }
        
        /* 5th: add sessioncalibration */
        migrator.registerMigration("createSessionCalibration") { db in
            try db.create(table: "sessionCalibration") { t in
                t.autoIncrementedPrimaryKey("id")

                t.column("sessionId", .integer)
                    .notNull()
                    .references("session", onDelete: .cascade)
                    .unique(onConflict: .replace)

                t.column("sourceTrialId", .integer)
                    .notNull()
                    .references("trial", onDelete: .cascade)

                t.column("creationDate", .datetime).notNull()

                t.column("gyroBiasX", .double).notNull()
                t.column("gyroBiasY", .double).notNull()
                t.column("gyroBiasZ", .double).notNull()
            }
        }
        
        return migrator
    }
}
