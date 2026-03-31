//
//  AppDatabase+SessionWrites.swift
//  Bounce Companion
//
//  Created by Moose  on 22.03.26.
//
import Foundation
import GRDB

extension AppDatabase {
    func createSession(name: String? = nil) async throws -> Int64 {
        try await dbWriter.write { db in
            var session = Session(
                creationDate: Date(),
                modificationDate: Date(),
                name: name
            )
            try session.insert(db)
            return session.id ?? 0
        }
    }
}
