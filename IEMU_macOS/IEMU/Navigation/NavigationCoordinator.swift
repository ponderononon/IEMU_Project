//
//  Coordinator.swift
//  NavigationExplorationImmoSnap
//
//  Created by Moose  on 20.01.26.
//
import Observation
import Foundation
import SwiftUI

enum MeasurementRoute: Hashable {
    case mainMeasurement
}

enum DataRoute: Hashable {
    case mainData
}

@Observable
final class NavigationCoordinator {
    
    let appDatabase: AppDatabase
    
    var selectedTab: AppTabs = .measurement
    
    var measurementPath: [MeasurementRoute] = []
    var dataPath: [DataRoute] = []
    
    init(appDatabase: AppDatabase) {
            self.appDatabase = appDatabase
        }
    
    @ViewBuilder func view(for route: MeasurementRoute) -> some View {
        switch route {
        case .mainMeasurement: MainMeasurementView(appDatabase: appDatabase)
        }
    }
        
    @ViewBuilder func view(for route: DataRoute) -> some View {
        switch route {
            case .mainData:
                MainDataView(appDatabase: appDatabase)
        }
    }
}
