//
//  MainDataViewModel.swift
//  Bounce Companion
//
//  Created by Moose  on 02.02.26.
//

import Foundation
import Observation
import GRDB
import SwiftUI

@Observable
@MainActor
final class MainDataViewModel {
    
    
    // MARK: - State
    enum LoadState {
        case loading
        case loaded([FilledParticipantWithTrialsAndRecording])
        case failed(String)
    }
    
    var state: LoadState = .loading
    
    /* participants with trials derived from the .loaded() above */
    var loadedParticipants: [FilledParticipantWithTrialsAndRecording] {
        guard case .loaded(let participants) = state else { return [] }
        return participants
    }
    
    // cache: trialId -> summary
    var imuRecordings: [Int64: ImuRecording] = [:]
    
    // prevents duplicate fetches
    @ObservationIgnored private var loadingSummaries = Set<Int64>()
    
    // MARK: - Dependencies
    
    let appDatabase: AppDatabase
    @ObservationIgnored private var cancellable: AnyDatabaseCancellable?
    
    @ObservationIgnored private let csvExportService = CsvExportService()
    @ObservationIgnored private let imuExportTransformer = ImuExportTransformer()

    
    // MARK: - Init
    
    init(appDatabase: AppDatabase) {
        self.appDatabase = appDatabase
        observe()
    }
    
    // MARK: - Observation
    
    private func observe() {
        cancellable = appDatabase.observeParticipantsWithTrialsAndRecording(
            onError: { [weak self] error in
                self?.state = .failed(error.localizedDescription)
            },
            onChange: { [weak self] items in
                let filtered = items.filter { $0.participant.name != Participant.calibrationName }
                self?.state = .loaded(filtered)
            }
        )
    }
    
    
    /* function used on the export button, to preselect one or all participants */
    func initialExportSelection(
        tappedParticipantID: Int64?
    ) -> Set<Int64> {
        if let tappedParticipantID {
            return [tappedParticipantID]
        } else {
            return Set(loadedParticipants.map(\.id))
        }
    }
    
    /* */
    func participantsForExport(selectedIDs: Set<Int64>) -> [FilledParticipantWithTrialsAndRecording] {
        loadedParticipants.filter { selectedIDs.contains($0.id) }
    }
    
    func exportParticipants(selectedIDs: Set<Int64>) async throws -> CSVDocument {
        print(selectedIDs) // empty
        let rawRows = try await appDatabase.fetchImuExportRows(participantIDs: selectedIDs)
        let csvRows = imuExportTransformer.makeCsvRows(from: rawRows)
        let csv = csvExportService.makeCsv(from: csvRows)
        return CSVDocument(text: csv)
    }
    
}

extension MainDataViewModel {
    
    @MainActor
    func addParticipant(name: String) async {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        do {
            let _ = try await appDatabase.createParticipant(name: trimmed)
        } catch {
            assertionFailure("Failed to create participant: \(error)")
        }
    }
    
    @MainActor
        func deleteSelection(participantIDs: Set<Int64>, trialIDs: Set<Int64>) async {
            do {
                if !trialIDs.isEmpty {
                    try await appDatabase.deleteTrials(trialIDs)
                }

                if !participantIDs.isEmpty {
                    try await appDatabase.deleteParticipants(participantIDs)
                }
            } catch {
                assertionFailure("Failed to delete selection: \(error)")
            }
        }
    
    @MainActor
    func showCalibration(sessionId: Int64) async throws -> SessionCalibration? {
        do {
           return try await appDatabase.debugSessionCalibration(forSessionId: sessionId)
        } catch {
            assertionFailure("Failed to fetch calibration: \(error)")
        }
        return nil
    }
}
