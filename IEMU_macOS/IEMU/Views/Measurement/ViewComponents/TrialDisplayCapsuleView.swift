//
//  TrialDisplayCapsule.swift
//  Bounce Companion
//
//  Created by Moose  on 02.02.26.
//

import SwiftUI

struct TrialDisplayCapsuleView: View {
    let placeholder: String
    
    var body: some View {
        HStack{
            Text(placeholder)
                .font(.callout.weight(.semibold))
                .frame(height: 36)
        }
        .padding(.horizontal)
            //.frame(width: 180)
            .glassEffect(.regular.interactive(), in: .capsule)
            
    }
}

#Preview {
    TrialDisplayCapsuleView(placeholder: "Trial 1")
}
