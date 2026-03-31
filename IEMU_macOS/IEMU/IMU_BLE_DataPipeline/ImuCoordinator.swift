//
//  ImuCoordinator.swift
//  Bounce Companion
//
//  Created by Moose  on 05.03.26.
//

import Foundation

enum RecordingPhase: Sendable {
    case idle
    case starting
    case recording
    case stopping
}

@MainActor
protocol ImuCoordinatorUISink: AnyObject {
    func didUpdate(phase: RecordingPhase, deviceName: String?, connection: BleConnectionState, error: String?, candidates: [BleDeviceCandidate], peripheralId: UUID?)
    func didCompleteTrial(_ trialId: Int64)
}

enum ImuCoordState: Sendable, Equatable {
    case idle
    case starting(trialId: Int64)
    case streaming(trialId: Int64)
    case stopping(trialId: Int64)
}

actor ImuCoordinator {
    private let ble: BleEventStream
    private let storage: ImuStorage

    private weak var ui: (any ImuCoordinatorUISink)?

    private var state: ImuCoordState = .idle
    private var connection: BleConnectionState = .disconnected
    private var deviceName: String?
    private var peripheralId: UUID?
    private var candidates: [UUID: BleDeviceCandidate] = [:]
    private var pendingConnectionId: UUID?

    init(ble: BleEventStream, storage: ImuStorage) {
        self.ble = ble
        self.storage = storage
    }

    func setUISink(_ sink: any ImuCoordinatorUISink) {
        self.ui = sink
    }

    // MARK: - Event loop

    func run() async {
        for await event in await ble.events() {
            await handle(event)
        }
    }

    // MARK: - UI intents

    func userStart(trialId: Int64) async {
        // We only truly start after GATT ready
        state = .starting(trialId: trialId)
        
        // If already ready, start immediately.
        // Otherwise, initiate connect.
        if peripheralId != nil {
            switch connection {
            case .connected:
                await maybeStartStreaming()
            default:
                break
            }
        } else {
            await ble.reconnect() // or scan/connect depending on your UX
        }

        
        await publish()
    }

    func userStop() async {
        guard case let .streaming(trialId) = state else { return }
        state = .stopping(trialId: trialId)
        await publish()

        await ble.setRecordingEnabled(false) // finalize on ACK
    }
    
    func userScan() async {
        candidates.removeAll()
        await ble.scan()
    }
    
    func userConnect(to id: UUID) async {
        pendingConnectionId = id
        await ble.connect(to: id)
        //await publish()
    }

    func userReconnect() async {
       await ble.reconnect()
    }
    
    func userDisconnect() async {
        state = .idle
        pendingConnectionId = nil
        peripheralId = nil
        await ble.disconnect()
        await publish()
    }

    func userForgetDevice() async {
        state = .idle
        pendingConnectionId = nil
        peripheralId = nil
        deviceName = nil
        candidates.removeAll()
        await ble.forgetOldDevice()
        await publish()
    }

    // MARK: - Handle BLE events

    private func handle(_ event: BleEvent) async {
        switch event {

        case .bluetoothState:
            return

        case .connectionState(let newLink):
            connection = newLink
            switch connection {
            case .disconnected, .error:
                pendingConnectionId = nil
                peripheralId = nil
            default:
                break
            }
            await publish()

        case .discovered(let pid, let name, let rssi):
            let now = Date()
            if var existing = candidates[pid] {
                existing.lastSeen = now
                existing.rssi = rssi
                if existing.name == nil { existing.name = name }
                candidates[pid] = existing
            } else {
                candidates[pid] = BleDeviceCandidate(id: pid, name: name, rssi: rssi, lastSeen: now)
            }
            await publish()

        case .connected(let pid, let name):
            peripheralId = pid
            if let name {
                deviceName = name
                UserDefaults.standard.set(name, forKey: "imuPeripheralName")
                    
            }
            pendingConnectionId = pid
            candidates[pid] = BleDeviceCandidate(id: pid, name: name, rssi: -127, lastSeen: Date())
            if let name { deviceName = name }
            await publish()

        case .gattReady(let pid):
            peripheralId = pid
            await maybeStartStreaming()

        case .data(let bytes):
            switch state {
            case .streaming, .stopping:
                await storage.ingest(raw: bytes)
            default:
                break
            }

        case .ctrlResponse(let rsp):
            await handleCtrl(rsp)

        case .disconnected(_, let err):
            state = .idle
            connection = .disconnected
            peripheralId = nil
            pendingConnectionId = nil
            candidates.removeAll()
            await publish(error: err)

        case .error(let msg):
            await publish(error: msg)
        }
    }

    private func maybeStartStreaming() async {
        guard case let .starting(trialId) = state else { return }
        guard let pid = peripheralId else {
            await publish(error: "No peripheralId on gattReady")
            return
        }

        do {
            _ = try await storage.begin(trialId: trialId, sensorId: pid.uuidString)
            // v inserted await
            await ble.setRecordingEnabled(true)
            // wait for start ACK to enter .streaming
        } catch {
            state = .idle
            await publish(error: "storage.begin failed: \(error)")
        }
    }

    private func handleCtrl(_ rsp: CtrlResponse) async {
        // Start ACK
        if rsp.cmd == 0x01, rsp.result == 0 {
            if case let .starting(trialId) = state {
                state = .streaming(trialId: trialId)
                await publish()
            }
            return
        }

        // Stop ACK => finalize storage => complete trial
        if rsp.cmd == 0x02, rsp.result == 0 {
            if case let .stopping(trialId) = state {
                do {
                    try await storage.finish(finalSeq: nil)
                } catch {
                    // still complete, but report
                    await publish(error: "storage.finish failed: \(error)")
                }

                state = .idle
                await publish()

                await MainActor.run { [weak ui] in
                    ui?.didCompleteTrial(trialId)
                }
            }
            return
        }

        // Non-OK responses: report
        await publish(error: "CTRL RSP cmd=0x\(String(rsp.cmd, radix: 16)) result=\(rsp.result) detail=\(rsp.detail)")
    }

    // MARK: - UI publishing

    private func publish(error: String? = nil) async {
        let phase: RecordingPhase = {
            switch state {
            case .idle: return .idle
            case .starting: return .starting
            case .streaming: return .recording
            case .stopping: return .stopping
            }
        }()

        
        if let pid = peripheralId, var c = candidates[pid] {
            switch connection {
            case .connected, .scanning:
                    c.lastSeen = Date()
                    candidates[pid] = c
                default:
                    break
            }
        }
        
        let name = deviceName
        let connection = connection
        
        let _ = Date().addingTimeInterval(-10)

        let list = candidates.values
          /*  .filter { candidate in
                guard let lastSeen = candidate.lastSeen else {
                    return candidate.id == selectedCandidateId
                }
                return lastSeen >= cutoff || candidate.id == selectedCandidateId
            }*/
            .sorted { ($0.rssi ?? -999) > ($1.rssi ?? -999) }
        
        // to fresh i always need to add the already connected one
        let selectedCandidateId = pendingConnectionId
        
        print(phase)
        await MainActor.run { [weak ui] in
            ui?.didUpdate(phase: phase, deviceName: name, connection: connection, error: error, candidates: list, peripheralId: selectedCandidateId)
        }
    }
}

public struct BleDeviceCandidate: Identifiable, Sendable, Equatable {
    public let id: UUID
    public var name: String?
    public var rssi: Int?
    public var lastSeen: Date?
}
