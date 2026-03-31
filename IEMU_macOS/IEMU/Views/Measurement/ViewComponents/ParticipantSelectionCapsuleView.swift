//
//  SelectionCapsuleView.swift
//  Bounce Companion
//
//  Created by Moose  on 02.02.26.
//

import SwiftUI

struct ParticipantSelectionCapsuleView: View {
    @Binding var selectedParticipant: Participant?
    
    var selectableParticipants: [Participant] = []
    
    let placeholder: String
    
    var body: some View {
        HStack{
            Menu {
                ForEach(selectableParticipants, id: \.self) { participant in
                    Button(action: {
                        self.selectedParticipant = participant
                    }) {
                        Text(participant.name)
                    }
                }
            } label: {
                Text("\(selectedParticipant?.name ?? placeholder)")
                    .font(.callout.weight(.semibold))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 140)
            .frame(height: 36)
            .padding(.horizontal)
            
            
        }
        .glassEffect(.regular.interactive(), in: .capsule)

    }
}

