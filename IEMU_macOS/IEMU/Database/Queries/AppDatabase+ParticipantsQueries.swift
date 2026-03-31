//
//  AppDatabase+ParticipantsQueries.swift
//  Bounce Companion
//
//  Created by Moose  on 08.03.26.
//

import GRDB
import Foundation

extension AppDatabase {

    func observeFilledParticipantsWithTrials(
        onError: @escaping (Error) -> Void,
        onChange: @escaping ([FilledParticipant]) -> Void
    ) -> AnyDatabaseCancellable {

        let observation = ValueObservation.tracking { db in
            try Participant
                .order { $0.name.collating(.localizedCaseInsensitiveCompare) }
                .including(all: Participant.trials)
                .asRequest(of: FilledParticipant.self)
                .fetchAll(db)
        }

        return observation.start(
            in: reader,
            scheduling: .async(onQueue: .main),
            onError: onError,
            onChange: onChange
        )
    }
    
    func observeParticipantsWithTrialsAndRecording(
            onError: @escaping (Error) -> Void,
            onChange: @escaping ([FilledParticipantWithTrialsAndRecording]) -> Void
        ) -> AnyDatabaseCancellable {

            let request = Participant
                .order { $0.name.collating(.localizedCaseInsensitiveCompare) }
                .including(all:
                    Participant.trials
                        .order(Column("creationDate"))
                        .including(optional: Trial.imuRecording.forKey("imuRecording"))
                        .including(optional: Trial.calibration.forKey("calibration"))
                                            
                )
                .asRequest(of: FilledParticipantWithTrialsAndRecording.self)

            let observation = ValueObservation.tracking { db in
                try request.fetchAll(db)
            }

            return observation.start(
                in: reader,
                scheduling: .async(onQueue: .main),
                onError: onError,
                onChange: onChange
            )
        }
}
