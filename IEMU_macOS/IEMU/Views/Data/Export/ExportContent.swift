//
//  ExportContent.swift
//  Bounce Companion
//
//  Created by Moose  on 14.03.26.
//
import SwiftUI
import UniformTypeIdentifiers

struct ExportContent: View {
    let participants: [FilledParticipantWithTrialsAndRecording]
    @Binding var showSheet: Bool

    @State private var selectedParticipantIDs: Set<Int64>
    
    @State private var isExporting = false
    @State private var isExporterPresented = false
    @State private var exportDocument: CSVDocument?
    
    let export:  @MainActor (Set<Int64>) async throws -> CSVDocument
    
    init(
        participants: [FilledParticipantWithTrialsAndRecording],
        initialSelectedParticipantIDs: Set<Int64>,
        showSheet: Binding<Bool>,
        export: @escaping  @MainActor (Set<Int64>) async throws -> CSVDocument
    ) {
        self.participants = participants
        self._showSheet = showSheet
        self._selectedParticipantIDs = State(initialValue: initialSelectedParticipantIDs)
        self.export = export
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header

            if participants.isEmpty {
                ContentUnavailableView(
                    "No participants",
                    systemImage: "tray",
                    description: Text("There is no data available for export.")
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        ForEach(participants, id: \.id) { participant in
                            ExportParticipantCardView(participant: participant,
                                                      isSelected: selectedParticipantIDs.contains(participant.id),
                                                      toggleParticipant: { toggleParticipant(participant.id) }
                            )
                        }
                    }
                }

                footer
            }
        }
        .frame(minWidth: 520, minHeight: 420)
        .padding()
        .fileExporter(
            isPresented: $isExporterPresented,
            document: exportDocument,
            contentType: .commaSeparatedText,
            defaultFilename: "imu_export"
        ) { result in
            switch result {
            case .success(let url):
                print("Saved to:", url)
                showSheet = false
            case .failure(let error):
                print("Export failed:", error)
            }
        }
    }

    private var header: some View {
        HStack {
            Text("Export")
                .font(.title)
                .fontWeight(.bold)

            Spacer()

            dismissButton(showSheet: $showSheet)
        }
        .padding(.top, 4)
    }

    private func dismissButton(showSheet: Binding<Bool>) -> some View {
        Button {
            showSheet.wrappedValue = false
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 36, height: 36)
                .glassEffect(.regular.interactive(), in: .circle)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.vertical, 12)
    }

    private func participantRow(_ item: FilledParticipantWithTrialsAndRecording) -> some View {
        let isSelected = selectedParticipantIDs.contains(item.id)

        return HStack {
            Button {
                toggleParticipant(item.id)
            } label: {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.headline)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 4) {
                Text(item.participant.name)
                    .font(.headline)

                Text("\(item.trials.count) trials")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
    }

    private func trialRow(_ trial: FilledTrialWithRecordingAndCalibration) -> some View {
        HStack {
            Text(trial.trial.name ?? "Unnamed trial")
                .padding(.leading, 28)

            Spacer()

            if let recording = trial.imuRecording {
                Text("\(recording.sampleCount) samples")
                    .foregroundStyle(.secondary)
            }
        }
        .font(.subheadline)
    }

    private var footer: some View {
        HStack {
            CapsuleButton(title: "Select all") {
                selectedParticipantIDs = Set(participants.map(\.id))
            }

            CapsuleButton(title: "Clear") {
                selectedParticipantIDs.removeAll()
            }

            Spacer()

            CapsuleButton(title: "Export to csv",
                          isLoading: isExporting) {
                let ids = selectedParticipantIDs
                print("snapshot ids:", ids)
                
                isExporting = true
                
                Task { @MainActor in
                    defer { isExporting = false }
                        do {
                            print(self.selectedParticipantIDs)
                            let document = try await export(ids)
                            exportDocument = document
                            isExporterPresented = true
                        } catch {
                            print("Export preparation failed:", error)
                        }
                    }
                }
            .disabled(selectedParticipantIDs.isEmpty)
        }
        .padding(.horizontal)
        .padding(.bottom)
    }

    private func toggleParticipant(_ id: Int64) {
        if selectedParticipantIDs.contains(id) {
            selectedParticipantIDs.remove(id)
        } else {
            selectedParticipantIDs.insert(id)
        }
    }
}


struct ExportParticipantCardView: View {
    let participant: FilledParticipantWithTrialsAndRecording
    let isSelected: Bool
    
    let toggleParticipant: () -> Void
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack{
                HStack {
                    Text(participant.participant.name).font(.headline)
                    Spacer()
                }
                .padding(12)
                .contentShape(Rectangle())
                .onTapGesture { toggleParticipant() }
                
                HStack {
                    Spacer()
                    Button {
                        toggleParticipant()
                    } label: {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 16)
                }
            }
            .background(Color(nsColor: .controlBackgroundColor))
        }
        .background {
            RoundedRectangle(cornerRadius: isSelected ? 12 : 50, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        }
        .overlay {
            RoundedRectangle(cornerRadius: isSelected ? 12 : 50, style: .continuous)
                .stroke(Color.primary.opacity(0.12))
        }
        .clipShape(RoundedRectangle(cornerRadius: isSelected ? 12 : 50, style: .continuous))
    }
    
}


struct CapsuleButton: View {
    let title: String
    var isLoading: Bool = false
    let action: () -> Void
    
    var body: some View {
        Button{
            guard !isLoading else { return }
            action()
        } label: {
            ZStack {
                Text(title)
                    .opacity(isLoading ? 0 : 1)

                if isLoading {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .padding(5)
        }
        .buttonStyle(.glass)
        .disabled(isLoading)
        .background {
            RoundedRectangle(cornerRadius: 50, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 50, style: .continuous)
                .stroke(Color.primary.opacity(0.12))
        }
    }
}
