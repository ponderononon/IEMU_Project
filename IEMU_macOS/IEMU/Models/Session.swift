//
//  Session.swift
//  Bounce Companion
//
//  Created by Moose  on 22.03.26.
//

import Foundation
import GRDB

struct Session: Identifiable, Codable, Equatable, Hashable, FetchableRecord, MutablePersistableRecord {
    var id: Int64?
    var creationDate: Date
    var modificationDate: Date
    var name: String?

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }

    enum Columns {
        static let id = Column(CodingKeys.id)
        static let creationDate = Column(CodingKeys.creationDate)
        static let modificationDate = Column(CodingKeys.modificationDate)
        static let name = Column(CodingKeys.name)
    }

    static let trials = hasMany(Trial.self)
    static let calibration = hasOne(SessionCalibration.self, using: ForeignKey(["sessionId"]))
}


struct FilledSessionWithCalibration: FetchableRecord, Decodable {
    let session: Session
    let calibration: SessionCalibration?
}

