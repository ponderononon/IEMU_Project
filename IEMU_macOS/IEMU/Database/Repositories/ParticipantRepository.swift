//
//  ParticipantRepository.swift
//  Bounce Companion
//
//  Created by Moose  on 02.02.26.
//

import Foundation
import GRDB

final class ParticipantRepository {

    private let dbQueue: DatabaseQueue

    init(dbQueue: DatabaseQueue) {
        self.dbQueue = dbQueue
    }

    // MARK: - Create

    func insert(name: String) throws -> Participant {
        try dbQueue.write { db in
            var participant = Participant(
                id: nil,
                creationDate: Date(),
                modificationDate: Date(),
                name: name
            )
            try participant.insert(db)
            return participant
        }
    }

    // MARK: - Read

    func fetchAll() throws -> [Participant] {
        try dbQueue.read { db in
            try Participant
                .order(Column("createdAt").desc)
                .fetchAll(db)
        }
    }

    func fetch(id: Int64) throws -> Participant? {
        try dbQueue.read { db in
            try Participant.fetchOne(db, key: id)
        }
    }

    func fetchWithTrials(id: Int64) throws -> Participant? {
        try dbQueue.read { db in
            try Participant
                .including(all: Participant.trials)
                .fetchOne(db)
        }
    }

    // MARK: - Delete

    func delete(id: Int64) throws {
        try dbQueue.write { db in
            _ = try Participant.deleteOne(db, key: id)
        }
    }
}
