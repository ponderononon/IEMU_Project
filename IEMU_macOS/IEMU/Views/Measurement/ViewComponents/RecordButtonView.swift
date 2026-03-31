//
//  RecordButton.swift
//  Bounce Companion
//
//  Created by Moose  on 26.01.26.
//

import SwiftUI

struct RecordButtonView: View {
    let isRecording: Bool
    let onToggleRecording: () -> Void
    let buttonDisabled: () -> Bool
    var body: some View {
        Button {
           onToggleRecording()
        } label: {
            ZStack{
                RoundedRectangle(cornerRadius: isRecording ? 12 : 68/2)
                    .frame(width: isRecording ? 52 : 68, height: isRecording ? 52 : 68)
                    .foregroundStyle(.red)
                    .animation(.easeInOut(duration: 0.3), value: isRecording)

                Circle().stroke(Color(.secondarySystemFill), lineWidth: 2).frame(width: 74, height: 74)
            }
            .padding(16)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.space, modifiers: [])
        .disabled(buttonDisabled())
    }
}

#Preview {
    let isRecording = false
    RecordButtonView(isRecording: isRecording) {
        print("pressed record button")
    } buttonDisabled: { false }
}
