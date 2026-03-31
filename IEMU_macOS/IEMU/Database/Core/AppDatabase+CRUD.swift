//
//  AppDatabase+CRUD.swift
//  Bounce Companion
//
//  Created by Moose  on 02.02.26.
//

import Foundation
import GRDB

/// generic database crud functions
extension AppDatabase {
    func save<T: MutablePersistableRecord>(_ record: inout T) throws {
        try dbWriter.write { db in
            print("trying to save: \(record)")
            try record.save(db)
        }
    }
    
    func update<T: MutablePersistableRecord>(_ record: inout T) throws {
        try dbWriter.write { db in
            print("trying to update: \(record)")
            try record.update(db)
        }
    }
    
    func deleteOne<T: MutablePersistableRecord>(_ record: inout T) throws {
        try dbWriter.write {db in
            _ = try record.delete(db)
        }
    }
}
