//
//  MainDataContent.swift
//  Bounce Companion
//
//  Created by Moose  on 12.03.26.
//

import SwiftUI

enum MainDataMode {
    case normal
    case editing
}

struct MainDataContent: View {
    let state: MainDataViewModel.LoadState
    @Binding var expanded: Set<Int64>

    let onRequestExport: (Int64?) -> Void
    let addParticipantToDb: (String) async -> Void
    
    @State private var showAddParticipant = false
    
    //Editing
    @State private var mode: MainDataMode = .normal
    @State private var selectedParticipantIDsForDelete = Set<Int64>()
    @State private var selectedTrialIDsByParticipant = [Int64: Set<Int64>]()
    let deleteParticipantsFromDB: (_ participantIDs: Set<Int64>, _ trialIDs: Set<Int64>) async -> Void
    
    //show SelectedTrial
    @Binding var trialToShow: TrialSheetItem?

    var body: some View {
        VStack(alignment: .leading) {
            header

            switch state {
            case .loading:
                ProgressView().padding()

            case .failed(let msg):
                ContentUnavailableView("Error", systemImage: "exclamationmark.triangle",
                                       description: Text(msg))

            case .loaded(let participants):
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(participants, id: \.id) { p in
                            let trialIDs = Set(p.trials.compactMap { $0.trial.id })
                            
                            ParticipantCardView(participant: p,
                                                isExpanded: bindingExpanded(p.id),
                                                onExportTrial: onRequestExport,
                                                mode: mode,
                                                isSelectedForDelete: selectedParticipantIDsForDelete.contains(p.id),
                                                isTrialSelected: { trialId in
                                                    selectedTrialIDsByParticipant[p.id]?.contains(trialId) ?? false
                                                },
                                                onDeleteToggleSelected: { toggleParticipantSelection(participantId: p.id, trialIDs: trialIDs) },
                                                onToggleTrialSelection: { trialId in
                                                    toggleTrialSelection(
                                                        participantId: p.id,
                                                        trialId: trialId
                                                    )
                                                },
                                                onSelectTrial: { trialId in
                                                    trialToShow = TrialSheetItem(id: trialId)
                                                })
                        }
                    }
                    .padding(.horizontal)
                    .padding(.vertical, 12)
                }
            }
        }
        .toolbar {
            Button {
                   withAnimation(.snappy(duration: 0.25)) {
                       if mode == .normal {
                           mode = .editing
                       } else {
                           mode = .normal
                           selectedParticipantIDsForDelete.removeAll()
                       }
                   }
               } label: {
                   Image(systemName: mode == .editing ? "xmark" : "pencil")
               }
            
            Button { showAddParticipant.toggle() } label: {
                Image(systemName: "plus")
            }
        }
        .sheet(isPresented: $showAddParticipant) {
            AddParticipantContent { name in
                await addParticipantToDb(name)
            }
        }
        
    }

    private var header: some View {
        HStack{
             Text("Participants")
                 .font(.title)
                 .fontWeight(.bold)
             Spacer()
            
            switch mode {
                    case .normal:
                        ExportButtonView(type: .textOnly("Export all"), id: nil, action: onRequestExport)
                            .padding(.trailing, 8)

                    case .editing:
                        Button {
                            let participantIDs = selectedParticipantIDsForDelete
                            let trialIDs = selectedTrialIDsForDeletion()
                            Task {
                                await deleteParticipantsFromDB(participantIDs, trialIDs)
                                await MainActor.run {
                                    withAnimation(.snappy(duration: 0.25)) {
                                        clearSelections()
                                        mode = .normal
                                    }
                                }
                            }
                        } label: {
                            Text(deleteButtonTitle)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(selectedParticipantIDsForDelete.isEmpty && !hasSelectedTrials ? .secondary : .primary)
                                .padding(.vertical, 8)
                                .padding(.horizontal, 10)
                                .glassEffect(.regular.interactive(), in: .capsule)
                                .contentShape(Rectangle())
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .padding(.trailing, 8)
                    }
         }
         .padding(.top)
         .padding(.horizontal)
    }

    private func bindingExpanded(_ pid: Int64) -> Binding<Bool> {
        Binding(
            get: { expanded.contains(pid) },
            set: { open in
                withAnimation(.snappy(duration: 0.25)) {
                    if open { expanded.insert(pid) } else { expanded.remove(pid) }
                }
            }
        )
    }
    
    private var hasSelectedTrials: Bool {
        selectedTrialIDsByParticipant.values.contains { !$0.isEmpty }
    }
    
    private var deleteButtonTitle: String {
           let participantCount = selectedParticipantIDsForDelete.count
           let trialCount = selectedTrialIDsForDeletion().count
           let total = participantCount + trialCount

        
         // cases for participants and trials
        return total == 0 ? "Select for Deletion" : "Delete"
       }
    

    
    private func toggleParticipantSelection(
           participantId: Int64,
           trialIDs: Set<Int64>
       ) {
           withAnimation(.snappy(duration: 0.2)) {
               if selectedParticipantIDsForDelete.contains(participantId) {
                   selectedParticipantIDsForDelete.remove(participantId)
                   selectedTrialIDsByParticipant[participantId] = []
               } else {
                   selectedParticipantIDsForDelete.insert(participantId)
                   selectedTrialIDsByParticipant[participantId] = trialIDs
               }
           }
       }

       private func toggleTrialSelection(
           participantId: Int64,
           trialId: Int64
       ) {
           var selectedTrials = selectedTrialIDsByParticipant[participantId] ?? []

           withAnimation(.snappy(duration: 0.2)) {
               // editing trial selection means the participant itself is no longer selected
               selectedParticipantIDsForDelete.remove(participantId)

               if selectedTrials.contains(trialId) {
                   selectedTrials.remove(trialId)
               } else {
                   selectedTrials.insert(trialId)
               }

               selectedTrialIDsByParticipant[participantId] = selectedTrials
           }
       }

       private func selectedTrialIDsForDeletion() -> Set<Int64> {
           Set(
               selectedTrialIDsByParticipant
                   .filter { !selectedParticipantIDsForDelete.contains($0.key) }
                   .flatMap { $0.value }
           )
       }

       private func clearSelections() {
           selectedParticipantIDsForDelete.removeAll()
           selectedTrialIDsByParticipant.removeAll()
       }
}

struct ParticipantCardView: View {
    let participant: FilledParticipantWithTrialsAndRecording
    @Binding var isExpanded: Bool
    let onExportTrial: (Int64?) -> Void
    
    let mode: MainDataMode
    let isSelectedForDelete: Bool
    let isTrialSelected: (Int64) -> Bool

    let onDeleteToggleSelected: () -> Void
    let onToggleTrialSelection: (Int64) -> Void
    
    let onSelectTrial: (Int64) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack{
                HStack {
                    Image(systemName: "chevron.right")
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    Text(participant.participant.name).font(.headline)
                    Spacer()
                }
                .padding(12)
                .contentShape(Rectangle())
                .onTapGesture { isExpanded.toggle() }
                
                HStack {
                    Spacer()
                    
                    switch mode {
                        case .normal:
                            ExportButtonView(type: .iconOnly, id: participant.id, action: onExportTrial)
                                .padding(.trailing, 8)

                        case .editing:
                            Button {
                                onDeleteToggleSelected()
                            } label: {
                                Image(systemName: isSelectedForDelete ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 18, weight: .medium))
                                    .frame(width: 26, height: 26)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .padding(.trailing, 8)
                        }
                }
            }
            .background(Color(nsColor: .controlBackgroundColor))   // 👈 occludes content behind it
            .zIndex(1)
           

            if isExpanded {
                VStack(alignment: .leading, spacing: 6) {
                    if participant.trials.isEmpty {
                        Text("No trials").foregroundStyle(.secondary)
                    } else {
                        ForEach(participant.trials, id: \.id) { t in
                            if let trialId = t.trial.id {
                                TrialRowView(trial: t,
                                             mode: mode,
                                             isSelected: isTrialSelected(trialId),
                                             onToggleSelected: { onToggleTrialSelection(trialId) },
                                             onExport: onExportTrial,
                                             onSelectTrial: onSelectTrial)
                            }
                        }
                    }
                }
                .zIndex(0)
                .transition(.opacity.combined(with: .move(edge: .top)))
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
        }
        .background {
            RoundedRectangle(cornerRadius: isExpanded ? 18 : 50, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        }
        .overlay {
            RoundedRectangle(cornerRadius: isExpanded ? 18 : 50, style: .continuous)
                .stroke(Color.primary.opacity(0.12))
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
    
}

struct TrialRowView: View {
    let trial: FilledTrialWithRecordingAndCalibration
    let mode: MainDataMode
    let isSelected: Bool
    let onToggleSelected: () -> Void
    let onExport: (Int64) -> Void
    let onSelectTrial: (Int64) -> Void

    var body: some View {
        let t = trial.trial
        let r = trial.imuRecording
        //let c = trial.calibration
        
        HStack(spacing: 8) {
            if let start = r?.creationDate ?? t.creationDate {
                Text(DateFormatter.timeThenShortDate.string(from: start))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(width: 120, alignment: .leading)
            }

            Text(t.name ?? "Unnamed trial")
                .frame(maxWidth: .infinity, alignment: .center)
                .foregroundStyle(mode == .normal || isSelected ? .primary : .secondary)


            
            switch mode {
                case .normal:
                    if let duration = r?.durationSeconds {
                        Text("\(duration, format: .number.precision(.fractionLength(4))) s")
                            .frame(width: 120, alignment: .trailing)
                    } else {
                        Text("0,00 s")
                            .foregroundStyle(.clear)
                            .frame(width: 120, alignment: .trailing)
                    }
                /*Text(trial.debugSummary)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                if let c {
                    Text("g: \(c.gyroBiasX, format: .number.precision(.fractionLength(3))) / \(c.gyroBiasY, format: .number.precision(.fractionLength(3))) / \(c.gyroBiasZ, format: .number.precision(.fractionLength(3)))")
                    
                                .frame(width: 180, alignment: .trailing)
                        } else {
                            Text("No calib")
                                .foregroundStyle(.secondary)
                                .frame(width: 180, alignment: .trailing)
                        }*/
                case .editing:
                    Button {
                        onToggleSelected()
                    } label: {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(isSelected ? .primary : .secondary)
                            .font(.system(size: 16, weight: .medium))
                            .frame(width: 120, alignment: .trailing)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            if let trialId = t.id  {
                onSelectTrial(trialId)
                //print("Tapped on trial with id: \(t.id)")
            }
        }
    }
}


struct ExportButtonView: View {
    enum ExportButtonType {
        case iconOnly
        case textOnly(String)
    }
    let type: ExportButtonType
    let id: Int64?
    var action: (Int64?) -> Void
    var body: some View {
        Button {
            action(id)
        } label: {
            switch type {
                case .iconOnly:
                    Image(systemName: "square.and.arrow.down")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 26, height: 26)
                        .glassEffect(.regular.interactive(), in: .circle)
                        .contentShape(Rectangle())
            case .textOnly(let title):
                    Text(title)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.vertical, 8)
                        .padding(.horizontal, 10)
                        .glassEffect(.regular.interactive(), in: .capsule)
                        .contentShape(Rectangle())
            }
            
        }
        .buttonStyle(.plain)
    }
}
