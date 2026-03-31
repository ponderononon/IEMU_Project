//
//  ContentView.swift
//  Bounce Companion
//
//  Created by Moose  on 26.01.26.
//

import SwiftUI

struct ContentView: View {
    @Environment(NavigationCoordinator.self) var coordinator
    
    var body: some View {
        ZStack{
            AppTabView()
        }
    }
}

#Preview {
    ContentView()
}
