//
//  AppTabs.swift
//  NavigationExplorationImmoSnap
//
//  Created by Moose  on 24.01.26.
//

enum AppTabs: Int, CaseIterable {
    case measurement = 0
    case data = 1
    
    var title: String {
        switch self {
        case .measurement:
            return "Record"
        case .data:
            return "Data"
        }
    }
    
    var icon: String {
        switch self {
        case .measurement:
            return "record.circle"
        case .data:
            return "tablecells"
        }
    }
}
