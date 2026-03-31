//
//  Trial.swift
//  Bounce Companion
//
//  Created by Moose  on 02.02.26.
//

import Foundation
import GRDB

enum TrialKind: String, Codable, CaseIterable, DatabaseValueConvertible {
    case measurement
    case calibration
}

struct Trial: Codable, FetchableRecord, MutablePersistableRecord, Identifiable, Equatable {

    // MARK: - Properties
    var id: Int64?
    var creationDate: Date?
    var name: String?
    var participantId: Int64?
    
    var sessionId: Int64?
    var kind: TrialKind
    
    mutating func didInsert(_ inserted: InsertionSuccess) {
        id = inserted.rowID
    }
    
    enum Columns {
        static let id = Column(CodingKeys.id)
        static let creationDate = Column(CodingKeys.creationDate)
        static let name = Column(CodingKeys.name)
        static let participantId = Column(CodingKeys.participantId)
        static let sessionId = Column(CodingKeys.sessionId)
        static let kind = Column(CodingKeys.kind)
        }
}

extension Trial {
    static let participant = belongsTo(Participant.self)
    static let session = belongsTo(Session.self)
}

extension Trial {
    static var calibrationTrials: QueryInterfaceRequest<Trial> {
        filter(Columns.kind == TrialKind.calibration.rawValue)
    }

    static var measurementTrials: QueryInterfaceRequest<Trial> {
        filter(Columns.kind == TrialKind.measurement.rawValue)
    }
}


extension Trial {
    // 1:1 (or 0:1) recording for a trial
    static let imuRecording = hasOne(
        ImuRecording.self,
        key: "imuRecording",
        using: ForeignKey(["trialId"])
    )
}

extension Trial {
    static let calibration = hasOne(
        SessionCalibration.self,
        through: session,
        using: Session.calibration
    )
}

struct FilledTrialWithRecordingAndCalibration: FetchableRecord, Decodable, Identifiable {
    let trial: Trial
    let imuRecording: ImuRecording?   
    let calibration: SessionCalibration?
    
    var id: Int64 { trial.id ?? 0 }
}


extension FilledTrialWithRecordingAndCalibration {
    var sessionId: Int64? {
        trial.sessionId
    }

    var gyroBias: GyroBias? {
        guard let calibration else { return nil }
        return GyroBias(
            x: calibration.gyroBiasX,
            y: calibration.gyroBiasY,
            z: calibration.gyroBiasZ
        )
    }

    var debugSummary: String {
        let trialId = trial.id.map(String.init) ?? "nil"
        let sessionId = trial.sessionId.map(String.init) ?? "nil"
        let calibrationSessionId = calibration.map { String($0.sessionId) } ?? "nil"
        let sourceTrialId = calibration.map { String($0.sourceTrialId) } ?? "nil"

        return "trialId=\(trialId) sessionId=\(sessionId) calibSessionId=\(calibrationSessionId) sourceTrialId=\(sourceTrialId)"
    }
}
