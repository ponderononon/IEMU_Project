//
//  ImuChartScreen.swift
//  Bounce Companion
//
//  Created by Moose  on 24.03.26.
//

import SwiftUI

struct ImuChartsScreen: View {
    let trialId: Int64
    @State private var viewModel: ImuChartsViewModel

    @Environment(\.dismiss) var dismiss
    
    init(trialId: Int64, db: AppDatabase) {
        self.trialId = trialId
        _viewModel = State(wrappedValue: ImuChartsViewModel(db: db, trialId: trialId))
        print("ImuChartsScreen init trialId =", trialId)
    }

    var body: some View {
            Group {
                if viewModel.isLoading {
                    ProgressView("Loading charts...")
                } else if let error = viewModel.errorMessage {
                    VStack(spacing: 12) {
                        Text("Failed to load charts")
                            .font(.headline)
                        Text(error)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                } else {
                    VStack(spacing: 0) {
                        header
                        ImuGridChartsView(bundle: viewModel.bundle)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
        }
        .frame(minWidth: 1200, minHeight: 700)
        .navigationTitle(viewModel.bundle.trialName ?? "IMU Charts")
        .task(id: trialId) {
            await viewModel.load(trialId: trialId)
        }
        
    }
    
    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    if let t = viewModel.trial {
                        
                        HStack{
                            
                            if let pname = viewModel.participantName {
                                Text("\(pname)")
                            } else if let pid = t.participantId {
                                Text("Participant ID: \(pid)")
                            }
                            
                            Text(" • ")
                            
                            Text(t.name ?? "Unnamed Trial")
                        }
                        .font(.title2)
                        .fontWeight(.semibold)
                        
                        if let date = t.creationDate {
                            Text(date.formatted(date: .abbreviated, time: .standard))
                                .font(.headline)
                                .foregroundStyle(.secondary)
                        }
                        
                        HStack {
                            Text("16 g")
                                .font(.headline)
                            
                            Text(" • ")
                            
                            if let odrHz = viewModel.odrHz {
                                Text("\(odrHz) Hz")
                                    .font(.headline)
                            } else {
                                Text("1620 Hz")
                                    .font(.headline)
                            }
                        }
                    }
                }
                
                Spacer()
                
                dismissButton()
            }
            .padding(.bottom, 6)
            
            Divider()
        }
        .padding(.horizontal, 20)
        .padding(.top, 18)
        .padding(.bottom, 4)
        .background(.background)
    }
       /* VStack{
            if let t = viewModel.trial {
                HStack {
                    Text(t.name ?? "Unnamed Trial")
                        .font(.headline)
                        .padding(.trailing, 12)
                    if let date = t.creationDate {
                        Text(date.formatted(date: .abbreviated, time: .standard))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    dismissButton()
                }
                
                if let pname = viewModel.participantName {
                    Text("Participant: \(pname)")
                        .font(.subheadline)
                } else if let pid = t.participantId {
                    Text("Participant ID: \(pid)")
                        .font(.subheadline)
                }
                
                HStack {
                    Divider()

                    Spacer()
                }
                .padding(.top, 4)
            }
        }
        
    }*/

    private func dismissButton() -> some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 36, height: 36)
                .glassEffect(.regular.interactive(), in: .circle)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
