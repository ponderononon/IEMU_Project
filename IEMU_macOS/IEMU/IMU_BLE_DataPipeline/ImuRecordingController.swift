//
//  ImuRecordingController.swift
//  Bounce Companion
//
//  Created by Moose  on 06.03.26.
//


import Foundation
import Observation

@MainActor
@Observable
final class ImuRecordingController: ImuCoordinatorUISink {
    
    // UI-facing state
    var phase: RecordingPhase = .idle
    var deviceName: String? = nil
    var connection: BleConnectionState = .disconnected
    var errorMessage: String? = nil
    var candidates: [BleDeviceCandidate] = []
    var selectedId: UUID? = nil
    
    var lastCompletedTrialId: Int64? = nil

    // Dependencies
    private let coordinator: ImuCoordinator

    // Lifetime
    private var runTask: Task<Void, Never>?

    init(coordinator: ImuCoordinator) {
        self.coordinator = coordinator
        // connect sink
        Task { await coordinator.setUISink(self) }
        // start event loop
        runTask = Task { await coordinator.run() }
    }

    func shutdown() {
            runTask?.cancel()
            runTask = nil
        }

    // MARK: - UI actions

    func start(trialId: Int64) {
        errorMessage = nil
        Task { await coordinator.userStart(trialId: trialId) }
    }

    func stop() {
        Task { await coordinator.userStop() }
    }
    
    func scan() {
        Task { await coordinator.userScan() }
    }
    
    func connectDevice(id: UUID) {
        Task { await coordinator.userConnect(to: id) }
    }

    func reconnect() {
        Task { await coordinator.userReconnect() }
    }

    func disconnect() {
        Task { await coordinator.userDisconnect() }
    }

    func forgetDevice() {
        Task { await coordinator.userForgetDevice() }
    }

    // MARK: - ImuCoordinatorUISink

    func didUpdate(phase: RecordingPhase, deviceName: String?, connection: BleConnectionState, error: String?, candidates: [BleDeviceCandidate], peripheralId: UUID?) {
        self.phase = phase
        self.deviceName = deviceName
        self.connection = connection
        self.errorMessage = error
        self.candidates = candidates
        print("candidates: \(candidates)")
        self.selectedId = peripheralId
    }

    func didCompleteTrial(_ trialId: Int64) {
        self.lastCompletedTrialId = trialId
    }
}

@MainActor
extension ImuRecordingController {
    var recordingUIState: RecordingUIState {
        RecordingUIState.from(connection: connection, phase: phase)
    }

    var recordButtonDisabled: Bool {
        connection != .connected // plus phase checks if you add phase
    }
    
    var isRecording: Bool {
        phase == .recording
    }
    
    var displayDeviceName: String {
        deviceName ?? "Unknown Sensor"
    }
}




