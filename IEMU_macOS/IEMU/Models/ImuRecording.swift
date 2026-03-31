//
//  ImuRecording.swift
//  Bounce Companion
//
//  Created by Moose  on 03.03.26.
//

import Foundation
import GRDB

struct ImuRecording: Codable, FetchableRecord, MutablePersistableRecord {
    static let databaseTableName = "imu_recording"
    var id: Int64?
    var creationDate: Date
    var trialId: Int64
    var sensorId: String
    var startSeq: Int64
    var endSeq: Int64?
    
    var endDate: Date?
    var sampleCount: Int
    var minTsUs: Int64?
    var maxTsUs: Int64?
    
    var odrHz: Int?
    var accRangeG: Int?
    var accScale: Double?
    var gyroRangeDps: Int?
    var gyroScale: Double?
    
    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
        print("succesfully inserted id for recording: \(String(describing: id))")}
}

extension ImuRecording {
    var durationUs: Int64? {
        guard let minTsUs, let maxTsUs else { return nil }
        return max(0, maxTsUs - minTsUs)
    }

    var durationSeconds: Double? {
        durationUs.map { Double($0) / 1_000_000.0 }
    }
}
