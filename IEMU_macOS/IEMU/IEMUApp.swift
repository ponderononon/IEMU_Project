//
//  IEMUApp.swift
//  IEMU
//
//  Created by Moose  on 31.03.26.
//

import SwiftUI

@main
struct IEMUApp: App {
    let appDatabase = AppDatabase.shared
    
    @State private var navigationCoordinator: NavigationCoordinator
    @State private var services: AppServices
    
    init() {
        _navigationCoordinator = State(initialValue: NavigationCoordinator(appDatabase: appDatabase))
        _services = State(initialValue: AppServices(db: appDatabase))
    }
    
    var body: some Scene {
        #if os(macOS)
        WindowGroup("My App") {
            ContentView()
                .environment(navigationCoordinator)
                .environment(services.recordingController)
                .appDatabase(appDatabase)
                .frame(minWidth: 600, idealWidth: 800, maxWidth: .infinity,
                       minHeight: 400, idealHeight: 600, maxHeight: .infinity)
        }
        .defaultSize(width: 800, height: 600) // macOS-only API
        .windowToolbarStyle(.unified)         // optional: macOS toolbar style
        #else
        WindowGroup {
            ContentView()
                .environment(navigationCoordinator)
                .environment(services.recordingController)
                .appDatabase(appDatabase)
        }
        #endif
    }
}


// MARK: - Give SwiftUI access to the database

extension EnvironmentValues {
    @Entry var appDatabase = AppDatabase.empty()
}

extension View {
    func appDatabase(_ appDatabase: AppDatabase) -> some View {
        self.environment(\.appDatabase, appDatabase)
    }
}
