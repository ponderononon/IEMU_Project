//
//  AppTabView.swift
//  NavigationExplorationImmoSnap
//
//  Created by Moose  on 22.01.26.
//
import SwiftUI

struct AppTabView: View {
    @Environment(NavigationCoordinator.self) private var coordinator
    private let tabs: [AppTabs] = AppTabs.allCases
        
    var body: some View {
        @Bindable var coordinator = coordinator

        Group {
            if #available(iOS 26.0, *) {
                modernTabs(selectedTab: $coordinator.selectedTab)
            } else {
                legacyTabs(selectedTab: $coordinator.selectedTab)
            }
        }
    }
    
    
// MARK: iOS26 TabView
    @available(iOS 26.0, *)
    private func modernTabs(selectedTab: Binding<AppTabs>) -> some View {
        TabView(selection: selectedTab) {
            ForEach(tabs, id: \.self) { tab in
                Tab(value: tab) {
                    tabRootView(for: tab)
                } label: {
                    modernTabLabel(for: tab)
                }
            }
        }
    }

    @available(iOS 26.0, *)
    @ViewBuilder
    private func modernTabLabel(for tab: AppTabs) -> some View {
            Label(tab.title, systemImage: tab.icon)
    }

// MARK: iOS17+18 TabView
    private func legacyTabs(selectedTab: Binding<AppTabs>) -> some View {
            TabView(selection: selectedTab) {
                ForEach(tabs, id: \.self) { tab in
                    tabRootView(for: tab)
                        .tabItem {
                            Label(tab.title, systemImage: tab.icon)
                        }
                        .tag(tab)
                }
            }
        }
}

extension AppTabView {
    @ViewBuilder
    private func tabRootView(for tab: AppTabs) -> some View {
        @Bindable var coordinator = coordinator

        switch tab {

        case .measurement:
            NavigationStack(path: $coordinator.measurementPath) {
                coordinator.view(for: .mainMeasurement)
                    .navigationDestination(for: MeasurementRoute.self) { route in
                        coordinator.view(for: route)
                    }
            }

        case .data:
            NavigationStack(path: $coordinator.dataPath) {
                coordinator.view(for: .mainData)
                    .navigationDestination(for: DataRoute.self) { route in
                        coordinator.view(for: route)
                    }
            }
            /* NavigationStack(path: $coordinator.dataPath) {
                    Text("DATA ROOT ✅")   // replace coordinator.view(for: .mainData) temporarily
                }
            NavigationStack(path: $coordinator.dataPath) {
                coordinator.view(for: .mainData)
                    .navigationDestination(for: DataRoute.self) { route in
                        coordinator.view(for: route)
                    }
            }*/
        }
    }
}
