//
//  AppDatabase+Trials.swift
//  Bounce Companion
//
//  Created by Moose  on 02.02.26.
//
import Foundation
import GRDB

extension AppDatabase {
   
    /* ======== CREATE ======== */
    
    /// Creates a trial and returns its new row id.
    func createTrial(
            participantId: Int64,
            sessionId: Int64,
            name: String,
            creationDate: Date = Date(),
            kind: TrialKind = .measurement
        ) async throws -> Int64 {
            try await dbWriter.write { db in
                var trial = Trial(
                    id: nil,
                    creationDate: creationDate,
                    name: name,
                    participantId: participantId,
                    sessionId: sessionId,
                    kind: kind
                )
                try trial.insert(db)
                guard let id = trial.id else {
                    throw DatabaseError(message: "Trial inserted but id is nil")
                }
                return id
            }
        }
    
    /* ======== DELETE ======== */
    func deleteTrials(_ trialIds: Set<Int64>) async throws {
        try await dbWriter.write { db in
            _ = try Trial.deleteAll(db, keys: Array(trialIds))
        }
    }
    
    func deleteAllTrials() throws {
            try dbWriter.write { db in
                _ = try Trial.deleteAll(db)
            }
        }
}
