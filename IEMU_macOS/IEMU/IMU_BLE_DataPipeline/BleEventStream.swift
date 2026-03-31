//
//  BleEventStream.swift
//  Bounce Companion
//
//  Created by Moose  on 05.03.26.
//

import Foundation
import CoreBluetooth

// MARK: - BLE UUIDs

// Advertisement
let imuAdvertisementUUID = CBUUID(string: "12345678-1234-1234-1234-1234567890ab")

// Service
let imuServiceUUID = CBUUID(string: "12345678-1234-5678-1234-56789ABCDEF0")

// Characteristics
let imuControlUUID     = CBUUID(string: "12345678-1234-5678-1234-56789ABCDEF1") // write / writeWithoutResponse
let imuControlRspUUID  = CBUUID(string: "12345678-1234-5678-1234-56789ABCDEF2") // indicate
let imuDataUUID        = CBUUID(string: "12345678-1234-5678-1234-56789ABCDEF3") // notify
let imuStatusUUID      = CBUUID(string: "12345678-1234-5678-1234-56789ABCDEF4") // notify

// MARK: - Events

public struct CtrlResponse: Sendable {
    public let cmd: UInt8
    public let result: UInt8
    public let detail: UInt16
}

public enum BleEvent: Sendable {
    // Bluetooth / connection lifecycle
    case bluetoothState(CBManagerState)
    case connectionState(BleConnectionState)

    // Identity / discovery
    case discovered(peripheralId: UUID, name: String?, rssi: Int)
    case connected(peripheralId: UUID, name: String?)
    case disconnected(peripheralId: UUID?, errorDescription: String?)

    // GATT readiness
    case gattReady(peripheralId: UUID)

    // IMU protocol
    case ctrlResponse(CtrlResponse)
    case data(Data)

    // Debug / errors
    case error(String)
}

public enum BleConnectionState: Sendable, Equatable {
    case disconnected
    case scanning
    case connecting
    case connected
    case error
}


// MARK: - BleEventStream

/// BLE-only: owns CoreBluetooth, emits events, offers a few BLE commands.
/// No DB. No trial logic. No SwiftUI state.
public final class BleEventStream: NSObject {
    // Public: consume events
    public func events() -> AsyncStream<BleEvent> {
        AsyncStream { continuation in
            self.continuation = continuation
            
            continuation.onTermination = { [weak self] _ in
                self?.bleQueue.async {
                    self?.continuation = nil
                }
            }
        }
    }

    // Public: controls
    public func scan() {
        bleQueue.async { [weak self] in
            self?._startScan(reason: .userScan)
        }
    }

    public func connect(to peripheralId: UUID) {
        bleQueue.async { [weak self] in
            guard let self else { return }

            shouldAutoReconnect = true

            // 1) already discovered in current scan session
            guard let p = discovered[peripheralId]?.peripheral else {
                emit(.error("Peripheral not in discovered cache: \(peripheralId)"))
                return
            }
            
            _connect(to: p, using: central)
        }
    }

    public func disconnect() {
        bleQueue.async { [weak self] in
            self?._disconnect(manual: true, clearSavedDevice: false)
        }
    }

    public func forgetOldDevice() {
        bleQueue.async { [weak self] in
            self?._disconnect(manual: true, clearSavedDevice: true)
        }
    }
    
    public func reconnect() {
        bleQueue.async { [weak self] in
            self?._tryReconnect()
        }
    }

    /// Writes start/stop command to control characteristic (if discovered).
    public func setRecordingEnabled(_ enabled: Bool) {
        bleQueue.async { [weak self] in
            guard let self else { return }
            guard let peripheral, let controlChar = imuControlChar else {
                emit(.error("Recording control not ready (no peripheral/char)"))
                return
            }
            
            let command: UInt8 = enabled ? 0x01 /* IMU_CMD_START_STREAM */
            : 0x02 /* IMU_CMD_STOP_STREAM */
            let reserved: UInt8 = 0x00
            let param: UInt16 = 0x0000
            
            let payload = Data([
                command,
                reserved,
                UInt8(param & 0xFF),          // param LSB
                UInt8((param >> 8) & 0xFF)    // param MSB
            ])
            
            peripheral.writeValue(payload, for: controlChar, type: .withoutResponse)
        }
    }

    /// Optional helper you may want downstream.
    public var connectedPeripheralId: UUID? { print("automatically retrieved id from peripheral"); return peripheral?.identifier }
    public var connectedPeripheralName: String? {
        if let cached = UserDefaults.standard.string(forKey: Self.udPeripheralNameKey) { return cached }
        return peripheral?.name
    }

    // MARK: - Init

    public override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: bleQueue) // main queue
    }

    // MARK: - Private
    private static let udPeripheralUUIDKey = "imuPeripheralUUID"
    private static let udPeripheralNameKey = "imuPeripheralName"
    
    // Queue
    private let bleQueue = DispatchQueue(label: "ble.eventstream.queue")

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?

    // characteristics
    private var imuControlChar: CBCharacteristic?
    private var imuControlRspChar: CBCharacteristic?
    private var imuDataChar: CBCharacteristic?
    private var imuStatusChar: CBCharacteristic?

    private var continuation: AsyncStream<BleEvent>.Continuation?

    private var connectionState: BleConnectionState = .disconnected
    private var scanTimeoutTask: Task<Void, Never>?
    private var reconnectTimeoutTask: Task<Void, Never>?
    
    private enum ScanReason: Equatable {
        case none
        case userScan
        case internalScan
    }

    private var scanReason: ScanReason = .none
    private var shouldAutoReconnect = true
    
    // Deduped scan cache
    private struct DiscoveredInfo {
        var peripheral: CBPeripheral
        var name: String?
        var lastRSSI: Int
        var bestRSSI: Int
        var lastSeen: Date
    }
    private var discovered: [UUID: DiscoveredInfo] = [:]

    //0x42 0x4F 0x55 0x4E 0x43 0x45 ("BOUNCE")
    private let bounceMarker = Data([0x42, 0x4F, 0x55, 0x4E, 0x43, 0x45])
    
    private func emit(_ e: BleEvent) {
        continuation?.yield(e)
    }
    
    private func isBounceSensor(advertisementData: [String: Any]) -> Bool {
            guard let mfg = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data else { return false }
            // exact match (your current firmware)
            if mfg == bounceMarker { return true }
            // future-proof a bit (if later you prepend a companyId etc.)
            if mfg.starts(with: bounceMarker) { return true }
            if mfg.range(of: bounceMarker) != nil { return true }
            return false
        }
    
    private func _startScan(reason: ScanReason, scanDurationInSec: Int = 5) {
        guard central.state == .poweredOn else {
            emit(.error("BLE not powered on yet"))
            return
        }
        
        discovered.removeAll()

        scanTimeoutTask?.cancel()
        scanReason = reason

        if case .userScan = reason {
            print("scanning visibly in _startScan")
            connectionState = .scanning
            emit(.connectionState(.scanning))
        }

        central.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )

        scanTimeoutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(scanDurationInSec))
            self?.bleQueue.async {
                guard let self else { return }

                self.central.stopScan()
                let finishedReason = self.scanReason
                self.scanReason = .none

                // nothing found so its disconnected
                switch finishedReason {
                    case .userScan, .internalScan:
                        switch self.connectionState {
                            case .scanning:
                                self.connectionState = .disconnected
                                self.emit(.connectionState(.disconnected))
                            default:
                                break
                            }

                    case .none:
                        break
                }
            }
        }
    }

    private func _disconnect(manual: Bool, clearSavedDevice: Bool) {
        scanTimeoutTask?.cancel()
        scanTimeoutTask = nil

        reconnectTimeoutTask?.cancel()
        reconnectTimeoutTask = nil

        central.stopScan()
        scanReason = .none

        if manual {
            shouldAutoReconnect = false
        }

        if clearSavedDevice {
            UserDefaults.standard.removeObject(forKey: Self.udPeripheralUUIDKey)
            UserDefaults.standard.removeObject(forKey: Self.udPeripheralNameKey)
        }

        if let p = peripheral {
            central.cancelPeripheralConnection(p)
        } else {
            clearGatt()
            peripheral = nil
            connectionState = .disconnected
            emit(.connectionState(.disconnected))
            emit(.disconnected(peripheralId: nil, errorDescription: nil))
        }
        
        // do a short scan, so the disconnected device is freshly back in the candidates list
        _startScan(reason: .internalScan, scanDurationInSec: 1)
    }
    
   /* private func _scan() {
        guard central.state == .poweredOn else {
            emit(.error("BLE not powered on yet"))
            return
        }
        
        discovered.removeAll()

        print("scanning")
        print(peripheral?.name ?? "no peripheral")
        connectionState = .scanning
        emit(.connectionState(.scanning))

        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])

        scanTimeoutTask?.cancel()
        scanTimeoutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            self?.bleQueue.async {
                guard let self else { return }
                switch self.connectionState {
                case .scanning:
                    if self.peripheral != nil {
                        print("keep rolling")
                        self.central.stopScan()
                        self.connectionState = .connected
                        self.emit(.connectionState(.connected))
                    } else {
                        self.central.stopScan()
                        self.connectionState = .disconnected
                        self.emit(.connectionState(.disconnected))
                    }
                default:
                    break
                }
            }
        }
    }*/

    private func _connect(to p: CBPeripheral, using central: CBCentralManager) {
        guard central.state == .poweredOn else {
                emit(.error("BLE not powered on yet"))
                return
            }
        
        // Don’t interrupt an active connect/connection
            switch connectionState {
            case .connecting, .connected:
                if peripheral?.identifier == p.identifier {
                    return
                }
                return
            case .disconnected, .scanning, .error:
                break
            }
        
        // End any scan session cleanly
            scanTimeoutTask?.cancel()
            scanTimeoutTask = nil
            scanReason = .none
            central.stopScan()

        // Reset stale GATT references before a fresh connect
            clearGatt()
        
        
        peripheral = p
        peripheral?.delegate = self

        connectionState = .connecting
        emit(.connectionState(.connecting))

        central.connect(p)
    }
    
    
    private func _tryReconnect() {
        guard central.state == .poweredOn else { return }
        guard shouldAutoReconnect else { return }

        reconnectTimeoutTask?.cancel()
        reconnectTimeoutTask = nil

        guard
            let idString = UserDefaults.standard.string(forKey: Self.udPeripheralUUIDKey),
            let uuid = UUID(uuidString: idString)
        else {
            connectionState = .disconnected
            emit(.connectionState(.disconnected))
            return
        }

        guard let known = central.retrievePeripherals(withIdentifiers: [uuid]).first else {
            connectionState = .disconnected
            emit(.connectionState(.disconnected))
            return
        }

        clearGatt()
        peripheral = known
        peripheral?.delegate = self

        central.connect(known)

        reconnectTimeoutTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            self?.bleQueue.async {
                guard let self else { return }

                guard case .connecting = self.connectionState else { return }

                if let p = self.peripheral {
                    self.central.cancelPeripheralConnection(p)
                }

                self.clearGatt()
                self.peripheral = nil
                self.connectionState = .disconnected
                self.emit(.connectionState(.disconnected))
            }
        }
    }
    
    private func clearGatt() {
        imuControlChar = nil
        imuControlRspChar = nil
        imuDataChar = nil
        imuStatusChar = nil
    }

    private func maybeEmitGattReady() {
        if imuControlChar != nil && imuControlRspChar != nil && imuDataChar != nil {
            if let pid = peripheral?.identifier {
                emit(.gattReady(peripheralId: pid))
            } else {
                print("gatt is not ready because no peripheral")
            }
        } else {
            print("gatt is not ready because no imuControlChar or imuControlRspChar or imuDataChar")
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension BleEventStream: CBCentralManagerDelegate {
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        emit(.bluetoothState(central.state))

        // when powered on try to reconnect, if not powered on, connection state is error
        if central.state == .poweredOn {
            _tryReconnect()
        } else {
            connectionState = .error
            emit(.connectionState(.error))
        }
    }

    public func centralManager(_ central: CBCentralManager,
                               didDiscover p: CBPeripheral,
                               advertisementData: [String : Any],
                               rssi RSSI: NSNumber) {
        guard isBounceSensor(advertisementData: advertisementData) else { return }

        let localName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = localName ?? p.name
        let rssi = RSSI.intValue
        let now = Date()

        if var existing = discovered[p.identifier] {
            let previousRSSI = existing.lastRSSI

            existing.lastSeen = now
            existing.bestRSSI = max(existing.bestRSSI, rssi)

            let nameImproved = (existing.name == nil && name != nil)
            let rssiJumped = abs(rssi - previousRSSI) >= 8

            existing.lastRSSI = rssi
            if nameImproved { existing.name = name }

            discovered[p.identifier] = existing

            if nameImproved || rssiJumped {
                emit(.discovered(peripheralId: p.identifier, name: existing.name, rssi: rssi))
            }
        } else {
            discovered[p.identifier] = DiscoveredInfo(
                peripheral: p,
                name: name,
                lastRSSI: rssi,
                bestRSSI: rssi,
                lastSeen: now
            )

            emit(.discovered(peripheralId: p.identifier, name: name, rssi: rssi))
        }
    }
    
    public func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
        reconnectTimeoutTask?.cancel()
        reconnectTimeoutTask = nil

        connectionState = .connected
        print("just connected")
        emit(.connectionState(.connected))

        UserDefaults.standard.set(p.identifier.uuidString, forKey: Self.udPeripheralUUIDKey)
        
        if let name = p.name, !name.isEmpty {
                UserDefaults.standard.set(name, forKey: Self.udPeripheralNameKey)
            }
        
        emit(.connected(peripheralId: p.identifier, name: connectedPeripheralName))

        p.discoverServices(nil)
    }

    public func centralManager(_ central: CBCentralManager,
                               didDisconnectPeripheral p: CBPeripheral,
                               error: Error?) {
        
        clearGatt()
        peripheral = nil
        
        connectionState = .disconnected
        emit(.connectionState(.disconnected))
        emit(.disconnected(peripheralId: p.identifier, errorDescription: error?.localizedDescription))

        guard shouldAutoReconnect else { return }
        guard UserDefaults.standard.string(forKey: Self.udPeripheralUUIDKey) != nil else { return }

    }

    public func centralManager(_ central: CBCentralManager,
                               didFailToConnect p: CBPeripheral,
                               error: Error?) {
        reconnectTimeoutTask?.cancel()
        reconnectTimeoutTask = nil

        clearGatt()
        peripheral = nil

        connectionState = .disconnected
        emit(.connectionState(.disconnected))
        emit(.error("Failed to connect: \(error?.localizedDescription ?? "unknown")"))
    }
}

// MARK: - CBPeripheralDelegate

extension BleEventStream: CBPeripheralDelegate {
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil else {
            emit(.error("Service discovery error: \(error!.localizedDescription)"))
            return
        }

        for s in peripheral.services ?? [] {
            peripheral.discoverCharacteristics(nil, for: s) // discover all (like you did)
        }
    }

    public func peripheral(_ peripheral: CBPeripheral,
                           didUpdateNotificationStateFor characteristic: CBCharacteristic,
                           error: Error?) {
        if let error {
            emit(.error("CCC enable failed for \(characteristic.uuid): \(error.localizedDescription)"))
        }
    }

    public func peripheral(_ peripheral: CBPeripheral,
                           didDiscoverCharacteristicsFor service: CBService,
                           error: Error?) {
        guard error == nil else {
            emit(.error("Characteristic discovery error: \(error!.localizedDescription)"))
            return
        }

        for c in service.characteristics ?? [] {
            switch c.uuid {
            case imuControlUUID:
                imuControlChar = c

            case imuControlRspUUID:
                imuControlRspChar = c
                if c.properties.contains(.indicate) || c.properties.contains(.notify) {
                    peripheral.setNotifyValue(true, for: c)
                }

            case imuDataUUID:
                imuDataChar = c
                if c.properties.contains(.notify) {
                    peripheral.setNotifyValue(true, for: c)
                }

            case imuStatusUUID:
                imuStatusChar = c
                if c.properties.contains(.notify) {
                    peripheral.setNotifyValue(true, for: c)
                }

            default:
                break
            }
        }

        maybeEmitGattReady()
    }

    public func peripheral(_ peripheral: CBPeripheral,
                           didUpdateValueFor characteristic: CBCharacteristic,
                           error: Error?) {
        if let error {
            emit(.error("Notify error: \(error.localizedDescription)"))
            return
        }
        guard let data = characteristic.value else { return }

        // Control response (indication)
        if characteristic.uuid == imuControlRspUUID {
            guard data.count >= 4 else { return }
            let rsp = CtrlResponse(
                cmd: data[0],
                result: data[1],
                detail: UInt16(data[2]) | (UInt16(data[3]) << 8)
            )
            emit(.ctrlResponse(rsp))
            return
        }

        // IMU stream data
        if characteristic.uuid == imuDataUUID {
            emit(.data(data))
            return
        }
    }
}
