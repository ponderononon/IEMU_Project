//
//  AppDatabase.swift
//  Bounce Companion
//
//  Created by Moose  on 02.02.26.
//

import Foundation
import GRDB

struct AppDatabase: Sendable {

    // MARK: - Database access
    let dbWriter: any DatabaseWriter

    // MARK: - Init
    init(_ dbWriter: any DatabaseWriter) throws {
        self.dbWriter = dbWriter
        try migrator.migrate(dbWriter)
        
    }
}



// MARK: - Database Opening or Creation

extension AppDatabase {
    /// The database for the application
    static let shared = makeShared()
    
    private static func makeShared() -> AppDatabase {
        do {
            // Apply recommendations from
            // <https://swiftpackageindex.com/groue/GRDB.swift/documentation/grdb/databaseconnections>
            
            // Create the "Application Support/Database" directory if needed
            let fileManager = FileManager.default
            let appSupportURL = try fileManager.url(
                for: .applicationSupportDirectory, in: .userDomainMask,
                appropriateFor: nil, create: true)
            let directoryURL = appSupportURL.appendingPathComponent("Database", isDirectory: true)
            try fileManager.createDirectory(at: directoryURL, withIntermediateDirectories: true)
            
            // Open or create the database
            let databaseURL = directoryURL.appendingPathComponent("bounce_companion_db.sqlite")
            let config = AppDatabase.makeConfiguration()
            let dbPool = try DatabasePool(path: databaseURL.path, configuration: config)
            
            print(databaseURL.path())
            // Create the AppDatabase
            let appDatabase = try AppDatabase(dbPool)
                        
            // Populate the database if it is empty, for better demo purpose.
            try appDatabase.createParticipantsIfEmpty()
            
            return appDatabase
        } catch {
            // Replace this implementation with code to handle the error appropriately.
            // fatalError() causes the application to generate a crash log and terminate.
            //
            // Typical reasons for an error here include:
            // * The parent directory cannot be created, or disallows writing.
            // * The database is not accessible, due to permissions or data protection when the device is locked.
            // * The device is out of space.
            // * The database could not be migrated to its latest schema version.
            // Check the error message to determine what the actual problem was.
            fatalError("Unresolved error \(error)")
        }
    }
    
    /// Creates an empty database for SwiftUI previews
    static func empty() -> AppDatabase {
        // Connect to an in-memory database
        // See https://swiftpackageindex.com/groue/GRDB.swift/documentation/grdb/databaseconnections
        let dbQueue = try! DatabaseQueue(configuration: AppDatabase.makeConfiguration())
        return try! AppDatabase(dbQueue)
    }
    
    /// Creates a database full of random players for SwiftUI previews
    static func random() -> AppDatabase {
        let appDatabase = empty()
        try! appDatabase.createParticipantsIfEmpty()
        return appDatabase
    }
    
}

import GRDB

extension AppDatabase {
    func debugPrintLatestSamples(limit: Int = 30, recordingId: Int64? = nil) async {
        do {
            try await dbWriter.read { db in
                let sql: String
                let args: StatementArguments

                if let rid = recordingId {
                    sql = """
                    SELECT id, recordingId, seq, ts_us, ax, ay, az, gx, gy, gz
                    FROM imu_sample
                    WHERE recordingId = ?
                    ORDER BY ts_us DESC, id DESC
                    LIMIT ?
                    """
                    args = [rid, limit]
                } else {
                    sql = """
                    SELECT id, recordingId, seq, ts_us, ax, ay, az, gx, gy, gz
                    FROM imu_sample
                    ORDER BY ts_us DESC, id DESC
                    LIMIT ?
                    """
                    args = [limit]
                }

                let rows = try Row.fetchAll(db, sql: sql, arguments: args)
                print("---- Latest imu_sample rows ----")
                for r in rows {
                    print("id:\(r["id"] as Int64) rec:\(r["recordingId"] as Int64) seq:\(r["seq"] as Int64) ts_us:\(r["ts_us"] as Int64) ax:\(r["ax"] as Int64) ay:\(r["ay"] as Int64) az:\(r["az"] as Int64) gx:\(r["gx"] as Int64) gy:\(r["gy"] as Int64) gz:\(r["gz"] as Int64)")
                }
                print("-------------------------------")
            }
        } catch {
            print("debugPrintLatestSamples error:", error)
        }
    }
}
