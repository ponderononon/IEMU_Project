//
//  AppDatabase+Reader.swift
//  Bounce Companion
//
//  Created by Moose  on 03.02.26.
//

import Foundation
import GRDB

// MARK: - Database Access: Reads

// This demo app does not provide any specific reading method, and instead
// gives an unrestricted read-only access to the rest of the application.
// In your app, you are free to choose another path, and define focused
// reading methods.
extension AppDatabase {
    /// Provides a read-only access to the database.
    var reader: any GRDB.DatabaseReader {
        dbWriter
    }
}
