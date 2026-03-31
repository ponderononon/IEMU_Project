//
//  ConnectionStatus.swift
//  Bounce Companion
//
//  Created by Moose  on 26.02.26.
//
import Foundation
import SwiftUI

// UI for BleConnectionState
// main enum is defined in BleEventStream
extension BleConnectionState {
    
   /* var displayTitle: String {
        switch self {
        case .disconnected:
            return "Not connected"
        case .scanning:
            return "Scanning for Bounce Sensor…"
        case .connecting:
            return "Connecting…"
        case .connected:
            return "Connected to Bounce Sensor 1"
        case .error:
            return "Connection error"
        }
    }*/

    var systemImage: String {
        switch self {
        case .connected:
            return "personalhotspot"
        case .scanning, .connecting:
            return "antenna.radiowaves.left.and.right"
        case .disconnected, .error:
            return "wifi.slash"
        }
    }

    var tintColor: Color {
        switch self {
        case .connected:
            return .green
        case .scanning, .connecting:
            return .orange
        case .disconnected:
            return .secondary
        case .error:
            return .red
        }
    }
}
