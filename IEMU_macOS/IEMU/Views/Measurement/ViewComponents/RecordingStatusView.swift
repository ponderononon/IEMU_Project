//
//  RecordingStatusView.swift
//  Bounce Companion
//
//  Created by Moose  on 02.02.26.
//

import SwiftUI

enum RecordingUIState: Equatable {
    case notReady
    case ready
    case recording
    case busy(String)
}

extension RecordingUIState {
    static func from(connection: BleConnectionState, phase: RecordingPhase) -> RecordingUIState {
        guard connection == .connected else { return .notReady }

        switch phase {
        case .idle:      return .ready
        case .starting:  return .busy("Starting…")
        case .recording: return .recording
        case .stopping:  return .busy("Stopping…")
        }
    }
}

struct RecordingStatusView: View {
    let state: RecordingUIState
    let trialKind: TrialKind?
    
    var body: some View {
        VStack(spacing: 12) {
            switch state {

            case .notReady:
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.largeTitle)
                    .foregroundStyle(.orange)

                Text("Not ready")
                    .font(.headline)
                    .foregroundStyle(.secondary)

            case .ready:
                Image(systemName: "circle")
                    .font(.largeTitle)
                    .foregroundStyle(.green)

                Text("Ready to record")
                    .font(.headline)

            case .recording:
                ProgressView()
                    .progressViewStyle(.circular)
                
                switch trialKind {
                    case .calibration:
                        Text("Calibrating")
                            .font(.headline)
                    case .measurement:
                        Text("Recording active")
                            .font(.headline)
                    case .none:
                        EmptyView()
                }
                
            default:
                EmptyView()
            }
        }
        .padding()
        .animation(.easeInOut, value: state)
    }
}

#Preview {
    RecordingStatusView(state: .ready, trialKind: .measurement)
}
