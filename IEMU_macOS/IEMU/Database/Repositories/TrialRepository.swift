//
//  TrialRepository.swift
//  Bounce Companion
//
//  Created by Moose  on 02.02.26.
//

import Foundation
import GRDB

final class TrialRepository {

    private let dbQueue: DatabaseQueue

    init(dbQueue: DatabaseQueue) {
        self.dbQueue = dbQueue
    }

    // MARK: - Create

    func insert(
        participantId: Int64,
        date: Date = Date(),
        outcome: String?
    ) throws -> Trial {
        try dbQueue.write { db in
            var trial = Trial(
                id: nil,
                creationDate: date,
                outcome: outcome,
                participantId: participantId
            )
            try trial.insert(db)
            return trial
        }
    }

    // MARK: - Read

    func fetch(id: Int64) throws -> Trial? {
        try dbQueue.read { db in
            try Trial.fetchOne(db, key: id)
        }
    }

    func fetchAll(for participantId: Int64) throws -> [Trial] {
        try dbQueue.read { db in
            try Trial
                .filter(Column("participantId") == participantId)
                .order(Column("date").desc)
                .fetchAll(db)
        }
    }

    // MARK: - Delete

    func delete(id: Int64) throws {
        try dbQueue.write { db in
            _ = try Trial.deleteOne(db, key: id)
        }
    }
}
