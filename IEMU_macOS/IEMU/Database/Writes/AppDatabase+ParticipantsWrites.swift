//
//  AppDatabase+Writes.swift
//  Bounce Companion
//
//  Created by Moose  on 02.02.26.
//

import Foundation
import GRDB

extension AppDatabase {
    
    /* ======== CREATE ======== */
    /// Create  folders if the database is empty.
        func createParticipantsIfEmpty() throws {
            try dbWriter.write { db in
                if try Participant.all().isEmpty(db) {
                    try createParticipants(db)
                }
            }
        }
        
        /// Support for `createFolders()`
        func createParticipants(_ db: Database) throws {
            for name in Participant.names {
                var participant = Participant(creationDate: Date(), modificationDate: Date(), name: name)
                try participant.insert(db)
            }
        }
    
    /// For in app participant creation
        func createParticipant(name: String) async throws -> Int64 {
                try await dbWriter.write { db in
                    var participant = Participant(
                        creationDate: Date(),
                        modificationDate: Date(),
                        name: name.trimmingCharacters(in: .whitespacesAndNewlines)
                    )
                    try participant.insert(db)
                    return participant.id ?? 0
                }
            }
    
    /* ======== DELETE ======== */
    func deleteParticipants(_ participantIds: Set<Int64>) async throws {
        try await dbWriter.write { db in
            _ = try Participant.deleteAll(db, keys: Array(participantIds))
        }
    }
    
    func deleteAllParticipants() throws {
            try dbWriter.write { db in
                _ = try Participant.deleteAll(db)
            }
        }
}

extension Participant {
    static let calibrationName = "Calibration"
}

extension AppDatabase {
    func calibrationParticipantId() async throws -> Int64 {
        try await dbWriter.write { db in
            if let existing = try Participant
                .filter(Participant.Columns.name == Participant.calibrationName)
                .fetchOne(db),
               let id = existing.id {
                return id
            }

            var participant = Participant(
                creationDate: Date(),
                modificationDate: Date(),
                name: Participant.calibrationName
            )
            try participant.insert(db)
            return participant.id ?? 0
        }
    }
}
