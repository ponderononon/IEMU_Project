//
//  SessionCalibration.swift
//  Bounce Companion
//
//  Created by Moose  on 22.03.26.
//

import Foundation
import GRDB

struct SessionCalibration: Identifiable, Codable, Equatable, Hashable, FetchableRecord, MutablePersistableRecord {
    var id: Int64?
    var sessionId: Int64
    var sourceTrialId: Int64
    var creationDate: Date

    var gyroBiasX: Double
    var gyroBiasY: Double
    var gyroBiasZ: Double

    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }

    enum Columns {
        static let id = Column(CodingKeys.id)
        static let sessionId = Column(CodingKeys.sessionId)
        static let sourceTrialId = Column(CodingKeys.sourceTrialId)
        static let creationDate = Column(CodingKeys.creationDate)
        static let gyroBiasX = Column(CodingKeys.gyroBiasX)
        static let gyroBiasY = Column(CodingKeys.gyroBiasY)
        static let gyroBiasZ = Column(CodingKeys.gyroBiasZ)
    }

    static let session = belongsTo(Session.self,
                                   using: ForeignKey(["sessionId"]))
    static let sourceTrial = belongsTo(Trial.self, key: "sourceTrial")
}
