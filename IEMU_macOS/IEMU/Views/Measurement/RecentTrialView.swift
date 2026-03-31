//
//  RecentTrialView.swift
//  Bounce Companion
//
//  Created by Moose  on 04.03.26.
//

import SwiftUI

struct RecentTrialView: View {
    @State var vm: RecentTrialViewModel
    
    init(appDatabase: AppDatabase, trialId: Int64) {
        _vm = State(initialValue: RecentTrialViewModel(appDatabase: appDatabase, trialId: trialId))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let t = vm.trial {
                HStack{
                    Text("Last recorded trial")
                        .font(.title2).bold()
                    
                    Spacer()
                    
                    

                }

                HStack {
                    Text(t.name ?? "Unnamed Trial")
                        .font(.headline)
                    Spacer()
                    if let date = t.creationDate {
                        Text(date.formatted(date: .abbreviated, time: .standard))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                if let pname = vm.participantName {
                    Text("Participant: \(pname)")
                        .font(.subheadline)
                } else if let pid = t.participantId {
                    Text("Participant ID: \(pid)")
                        .font(.subheadline)
                }

                Divider()

                // Placeholder for later:
                Text("Last 50 IMU samples")
                    .font(.headline)

                if vm.lastSamples.isEmpty {
                    Text("No samples saved for this trial yet.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    List(vm.lastSamples, id: \.id) { s in
                        HStack(spacing: 12) {
                            Text("#\(s.seq)")
                                .monospacedDigit()
                                .frame(width: 70, alignment: .leading)

                            Text("\(s.ts_us) µs")
                                .monospacedDigit()
                                .frame(width: 140, alignment: .leading)

                            Text("a[\(s.ax), \(s.ay), \(s.az)]  g[\(s.gx), \(s.gy), \(s.gz)]")
                                .monospaced()
                                .lineLimit(1)
                        }
                    }
                    .frame(minHeight: 220)
                    .frame(minWidth: 600)
                }

            } else {
                Text("Loading trial…")
                    .foregroundStyle(.secondary)
            }
                

            Spacer()
        }
        .padding()
        .onAppear {
            print("RecentTrialView: loading trialId=\(String(describing: vm.trial?.id))")
        }
    }
}


