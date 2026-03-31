//
//  AppDatabase+TrialsQueries.swift
//  Bounce Companion
//
//  Created by Moose  on 08.03.26.
//

import Foundation
import GRDB

extension AppDatabase {

    /// Observes: (Trial?, participantName?, lastSamples[<=limit])
    func observeRecentTrialBundle(
        trialId: Int64,
        sampleLimit: Int = 50,
        onError: @escaping (Error) -> Void,
        onChange: @escaping (_ trial: Trial?, _ participantName: String?, _ odrHz: Int?, _ samples: [ImuSampleRow]) -> Void
    ) -> AnyDatabaseCancellable {

        let observation = ValueObservation.tracking { db -> (Trial?, String?, Int?, [ImuSampleRow]) in
            let t = try Trial.fetchOne(db, key: trialId)

            let name: String?
            if let pid = t?.participantId {
                name = try String.fetchOne(
                    db,
                    sql: #"SELECT name FROM participant WHERE id = ?"#,
                    arguments: [pid]
                )
            } else {
                name = nil
            }

            // If it's truly 1:1, you can drop ORDER BY.
           /* let recordingId: Int64? = try Int64.fetchOne(
                db,
                sql: #"SELECT id FROM imu_recording WHERE trialId = ? LIMIT 1"#,
                arguments: [trialId]
            )*/
            
            let recordingRow = try Row.fetchOne(
                db,
                sql: #"SELECT id, odrHz FROM imu_recording WHERE trialId = ? LIMIT 1"#,
                arguments: [trialId]
            )

            let recordingId: Int64? = recordingRow?["id"]
            let odrHz: Int? = recordingRow?["odrHz"]

            let samples: [ImuSampleRow]
            if let recId = recordingId {
                samples = try ImuSampleRow
                    .filter(Column("recordingId") == recId)
                    .order(Column("ts_us").desc)
                    .limit(sampleLimit)
                    .fetchAll(db)
                    .reversed()
            } else {
                samples = []
            }

            return (t, name, odrHz, samples)
        }

        return observation.start(
            in: reader,
            scheduling: .async(onQueue: .main),
            onError: onError,
            onChange: { (t, name, odrHz, samples) in onChange(t, name, odrHz, samples) }
        )
    }
}
