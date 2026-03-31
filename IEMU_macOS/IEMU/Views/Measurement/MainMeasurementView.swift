//
//  MainMeasurementView.swift
//  Bounce Companion
//
//  Created by Moose  on 26.01.26.
//

import SwiftUI

struct MainMeasurementView: View {
    @Environment(ImuRecordingController.self) var imuController
    @State var viewModel: ParticipantTrialViewModel
    
    @State private var showRecentTrial = false

    init(appDatabase: AppDatabase) {
        _viewModel = State(initialValue: ParticipantTrialViewModel(appDatabase: appDatabase))
    }
    
    var body: some View {
        VStack {
            ZStack {
                HStack{
                    Spacer()
                    ConnectionDisplayCapsule()
                    Spacer()
                }
                .padding(.vertical, 8)
                
                
                if case .ready = viewModel.sessionPhase {
                HStack{
                    Spacer()
                    
                    Button {
                        viewModel.endSession()
                    } label: {
                        Text("End Session")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.red)
                            .padding(.vertical, 14)
                            .padding(.horizontal, 14)
                            .glassEffect(.regular.interactive(), in: .capsule)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .transition(.opacity.combined(with: .move(edge: .top)))
                }
                .padding(.vertical, 8)
                }
                
            }
            
            Spacer()
            
            Spacer()
            
            RecordingStatusView(state: imuController.recordingUIState, trialKind: viewModel.activeTrialKind)
                .animation(.snappy(duration: 0.25), value: viewModel.sessionPhase)
                .transition(.move(edge: .bottom))
            
            Spacer()
            
            if case .needsCalibration = viewModel.sessionPhase,
               !imuController.isRecording {
                VStack(spacing: 10) {
                    Text("Calibration required")
                        .font(.headline)

                    Text("Place the sensor on a flat surface and record a short calibration.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            
            RecordButtonView(isRecording: imuController.isRecording) {
                
                if imuController.isRecording {
                    imuController.stop()
                } else {
                    Task { @MainActor in
                        await viewModel.startNextRecording()
                        guard let trialId = viewModel.activeTrialId else {
                            assertionFailure("No active trial to record")
                            return
                        }
                        imuController.start(trialId: trialId)
                    }
                }
            } buttonDisabled: {
                imuController.recordButtonDisabled || !viewModel.canRecordNow
            }
            .padding(.bottom, 6)
            
           /* HStack(spacing: 10) {
                Spacer()
                ParticipantSelectionCapsuleView(
                    selectedParticipant: Binding(
                        get: { viewModel.selectedParticipant },
                        set: { viewModel.selectedParticipantId = $0?.id }
                    ),
                    selectableParticipants: viewModel.selectableParticipants,
                    placeholder: "Select Participant"
                )
                TrialDisplayCapsuleView(placeholder: " Trial \(viewModel.displayTrialNumber, default: "")")
                Spacer()
            }*/
            sessionControls
                .animation(.snappy(duration: 0.25), value: viewModel.sessionPhase)
                .padding(.bottom, 6)
            
            
        }
        .padding()
        .onChange(of: imuController.lastCompletedTrialId) { _, newId in
            guard let newId else { return }
            
            Task { @MainActor in
                let trialKind = await viewModel.handleCompletedTrial(trialId: newId)
                
                if trialKind == .measurement {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                        showRecentTrial = true
                    }
                }
            }
        }
        .sheet(isPresented: $showRecentTrial) {
            if let id = imuController.lastCompletedTrialId {
                    ImuChartsScreen(trialId: id, db: viewModel.appDatabase)
            } else {
                Text("No recent trial").padding()
            }
        }
    }
    
    @ViewBuilder
    private var sessionControls: some View {
        switch viewModel.sessionPhase {
        case .noSession:
            Button {
                Task { @MainActor in
                    await viewModel.createSession()
                }
            } label: {
                Text("Start Session")
                    .font(.callout.weight(.semibold))
                    .padding(.vertical, 12)
                    .padding(.horizontal, 14)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .transition(.opacity.combined(with: .move(edge: .bottom)))

        case .needsCalibration:
           
                Button {
                    viewModel.endSession()
                } label: {
                    Text("End Session")
                        .font(.callout.weight(.semibold))
                        .padding(.vertical, 12)
                        .padding(.horizontal, 14)
                        .glassEffect(.regular.interactive(), in: .capsule)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            

        case .ready:
            HStack(spacing: 10) {
                Spacer()

                ParticipantSelectionCapsuleView(
                    selectedParticipant: Binding(
                        get: { viewModel.selectedParticipant },
                        set: { viewModel.selectedParticipantId = $0?.id }
                    ),
                    selectableParticipants: viewModel.selectableParticipants,
                    placeholder: "Select Participant"
                )

                TrialDisplayCapsuleView(
                    placeholder: " Trial \(viewModel.displayTrialNumber, default: "")"
                )

                Spacer()
            }
            .transition(.opacity.combined(with: .move(edge: .bottom)))
        }
    }
}

#Preview {
    MainMeasurementView(appDatabase: .empty())
}
