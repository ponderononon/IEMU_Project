//
//  MainMeasurementViewModel.swift
//  Bounce Companion
//
//  Created by Moose  on 02.02.26.
//


import Foundation
import Observation
import GRDB

enum MeasurementSessionPhase: Equatable {
    case noSession
    case needsCalibration(sessionId: Int64)
    case ready(sessionId: Int64, calibrationId: Int64)
}

@Observable
@MainActor
final class ParticipantTrialViewModel {

    // MARK: - State

    var participants: [FilledParticipant] = []
    var selectedParticipantId: Int64?

    var activeSessionId: Int64?
    var activeSessionCalibration: SessionCalibration?
    
    var activeTrialId: Int64?
    var activeTrialKind: TrialKind?
    
    var activeTrialNumber: Int?
    var displayTrialNumber: Int? {
        activeTrialNumber ?? nextTrialNumber
    }
    
    var sessionPhase: MeasurementSessionPhase {
        guard let activeSessionId else {
            return .noSession
        }

        guard let calibration = activeSessionCalibration,
              let calibrationId = calibration.id
        else {
            return .needsCalibration(sessionId: activeSessionId)
        }

        return .ready(sessionId: activeSessionId, calibrationId: calibrationId)
    }
    
    var canRecordNow: Bool {
        switch sessionPhase {
        case .noSession:
            return false
        case .needsCalibration:
            return true
        case .ready:
            return selectedParticipantId != nil
        }
    }
    
    // MARK: - Dependencies

    let appDatabase: AppDatabase
    @ObservationIgnored private var cancellable: AnyDatabaseCancellable?

    // MARK: - Init

    init(appDatabase: AppDatabase) {
        self.appDatabase = appDatabase
        observeParticipants()
    }
}

extension ParticipantTrialViewModel {
        func observeParticipants() {
            cancellable = appDatabase.observeFilledParticipantsWithTrials(
                onError: { print("Participant observation error:", $0) },
                onChange: { [weak self] participants in
                    guard let self else { return }
                    self.participants = participants

                    if let id = self.selectedParticipantId,
                       !participants.contains(where: { $0.participant.id == id }) {
                        self.selectedParticipantId = nil
                    }
                }
            )
        }
}

extension ParticipantTrialViewModel {
    
    var selectableParticipants: [Participant] {
        participants
            .map(\.participant)
            .filter { $0.name != Participant.calibrationName }
    }

    var selectedParticipant: Participant? {
        participants
            .map(\.participant)
            .first {
                        $0.id == selectedParticipantId &&
                        $0.name != Participant.calibrationName
                    }
    }

    /// The next trial number (what you actually want)
    var nextTrialNumber: Int? {
        guard let filled = participants.first(where: {
            $0.participant.id == selectedParticipantId
        }) else {
            return nil
        }

        return filled.trials.count + 1
    }
}

extension ParticipantTrialViewModel {
    
    @MainActor
    func startNextRecording() async {
        switch sessionPhase {
        case .noSession:
            assertionFailure("Cannot start recording without an active session")

        case .needsCalibration(let sessionId):
            await startCalibrationTrial(sessionId: sessionId)

        case .ready(let sessionId, _):
            await startMeasurementTrial(sessionId: sessionId)
        }
    }
    
    @MainActor
    private func startCalibrationTrial(sessionId: Int64) async {
        do {
            let calibrationParticipantId = try await appDatabase.calibrationParticipantId()

            let newId = try await appDatabase.createTrial(
                participantId: calibrationParticipantId,
                sessionId: sessionId,
                name: "Calibration",
                kind: .calibration
            )

            activeTrialId = newId
            activeTrialKind = .calibration
            activeTrialNumber = nil
        } catch {
            assertionFailure("Failed to create calibration trial: \(error)")
        }
    }
    
    @MainActor
    private func startMeasurementTrial(sessionId: Int64) async {
        guard let participantId = selectedParticipantId,
              let nextTrialNumber = nextTrialNumber
        else {
            assertionFailure("No participant or trial number for measurement")
            return
        }

        do {
            let newId = try await appDatabase.createTrial(
                participantId: participantId,
                sessionId: sessionId,
                name: "Trial \(nextTrialNumber)",
                kind: .measurement
            )
            activeTrialId = newId
            activeTrialKind = .measurement
            activeTrialNumber = nextTrialNumber
        } catch {
            assertionFailure("Failed to create measurement trial: \(error)")
        }
    }
    
    /*
    @MainActor
    func startTrial() async {
        print("trial started")
        guard let participantId = selectedParticipantId,
              let nextTrialNumber = nextTrialNumber
        else {
            print("no participant")
            return
        }

        do {
            let newId = try await appDatabase.createTrial(
                participantId: participantId,
                name: "Trial \(nextTrialNumber)"
            )
            activeTrialId = newId
            activeTrialNumber = nextTrialNumber
        } catch {
            assertionFailure("Failed to create trial: \(error)")
        }
    }*/
     
    @MainActor
    func handleCompletedTrial(trialId: Int64) async -> TrialKind? {
        guard let finishedKind = activeTrialKind else {
            stopTrial()
            return nil        }

        switch finishedKind {
        case .calibration:
            await completeCalibration(from: trialId)

        case .measurement:
            break
        }

        stopTrial()
        
        return finishedKind
    }
    
    @MainActor
    func stopTrial() {
        guard activeTrialId != nil else { return }

        activeTrialId = nil
        activeTrialNumber = nil
        activeTrialKind = nil
    }
    
    @MainActor
    private func completeCalibration(from trialId: Int64) async {
        guard let sessionId = activeSessionId else {
            assertionFailure("Calibration finished without an active session")
            return
        }

        do {
            let gyroBias = try await appDatabase.computeAverageGyroBias(forTrialId: trialId)

            let calibrationId = try await appDatabase.createSessionCalibration(
                sessionId: sessionId,
                sourceTrialId: trialId,
                gyroBiasX: gyroBias.x,
                gyroBiasY: gyroBias.y,
                gyroBiasZ: gyroBias.z
            )

            activeSessionCalibration = SessionCalibration(
                id: calibrationId,
                sessionId: sessionId,
                sourceTrialId: trialId,
                creationDate: Date(),
                gyroBiasX: gyroBias.x,
                gyroBiasY: gyroBias.y,
                gyroBiasZ: gyroBias.z
            )
            //print(activeSessionCalibration)
        } catch {
            assertionFailure("Failed to complete calibration: \(error)")
        }
    }
    
   
    
}

extension ParticipantTrialViewModel {
    
    @MainActor
    func createSession() async {
        guard activeSessionId == nil else { return }

        do {
            let sessionId = try await appDatabase.createSession()
            activeSessionId = sessionId
            activeSessionCalibration = nil
        } catch {
            assertionFailure("Failed to create session: \(error)")
        }
    }
    
    @MainActor
    func endSession() {
        activeSessionId = nil
        activeSessionCalibration = nil
        activeTrialId = nil
        activeTrialKind = nil
        activeTrialNumber = nil
        selectedParticipantId = nil
    }
}
