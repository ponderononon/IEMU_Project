//
//  ImuSampleRow.swift
//  Bounce Companion
//
//  Created by Moose  on 03.03.26.
//
import Foundation
import GRDB

struct ImuSampleRow: Codable, FetchableRecord, PersistableRecord, Identifiable {
    static let databaseTableName = "imu_sample"
    
    var id: Int64?
    
    var recordingId: Int64
    var seq: Int64
    var ts_us: Int64
    var ax: Int16
    var ay: Int16
    var az: Int16
    var gx: Int16
    var gy: Int16
    var gz: Int16
    
    mutating func didInsert(_ inserted: InsertionSuccess) {
            id = inserted.rowID
        }
}
