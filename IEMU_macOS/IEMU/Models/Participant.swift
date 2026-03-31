//
//  Participant.swift
//  Bounce Companion
//
//  Created by Moose  on 02.02.26.
//

import Foundation
import GRDB

struct Participant: Identifiable, Codable, Equatable, Hashable, FetchableRecord, MutablePersistableRecord {
    
    // MARK: - Properties
    var id: Int64?
    var creationDate: Date
    var modificationDate: Date
    var name: String

    /// Update auto-incremented id upon successful insertion
        mutating func didInsert(_ inserted: InsertionSuccess) {
            id = inserted.rowID
        }

    enum Columns {
        static let id = Column(CodingKeys.id)
        static let creationDate = Column(CodingKeys.creationDate)
        static let modificationDate = Column(CodingKeys.modificationDate)
        static let name = Column(CodingKeys.name)
        }

    static let trials = hasMany(Trial.self, key: "trials", using: ForeignKey(["participantId"]))

    static let names = [
        "Arthur", "Barbara", "Frederik","Yvon"]
}

struct FilledParticipant: FetchableRecord, Codable {
    let participant: Participant
    let trials: [Trial]
}

struct FilledParticipantWithTrialsAndRecording: FetchableRecord, Decodable, Identifiable {
    let participant: Participant
    let trials: [FilledTrialWithRecordingAndCalibration]   

    var id: Int64 { participant.id ?? 0 }
}
