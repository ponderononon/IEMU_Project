//
//  ConnectionDisplayCapsule.swift
//  Bounce Companion
//
//  Created by Moose  on 26.01.26.
//

import SwiftUI

struct ConnectionDisplayCapsule: View {
    @Environment(ImuRecordingController.self) var imuController
    @State var showScanSheet: Bool = false
    
    private var capsuleState: BleConnectionState {
        imuController.connection == .scanning ? .disconnected : imuController.connection
    }
    
    var body: some View {
        HStack {
            Image(systemName: capsuleState.systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(capsuleState.tintColor)

            Text(connectionTitle)
                .font(.subheadline.weight(.semibold))
                .padding(.trailing, 2)
            
            Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .semibold))
                .frame(width: 24, height: 24)
                .glassEffect(.regular.interactive(), in: .circle)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .glassEffect(.regular, in: .capsule)
        .onTapGesture {
            showScanSheet.toggle()
        }
        .sheet(isPresented: $showScanSheet) {
                ScanSheet()
        }
    }
      
    private var connectionTitle: String {
            switch imuController.connection {
            case .connected:
                return "Connected to \(imuController.displayDeviceName)"
            case .connecting:
                return "Connecting to \(imuController.displayDeviceName)…"
            case .scanning:
                return "Not connected"
            case .disconnected:
                return "Not connected"
            case .error:
                return "Connection error"
            }
        }
}

struct ScanSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ImuRecordingController.self) var imuController
    private static let udPeripheralUUIDKey = "imuPeripheralUUID"
    private static let udPeripheralNameKey = "imuPeripheralName"
    
    @State private var isSpinning: Bool = false
    
    private var savedSensor: BleDeviceCandidate? {
        guard
            let savedIdString = UserDefaults.standard.string(forKey: Self.udPeripheralUUIDKey),
            let savedId = UUID(uuidString: savedIdString)
        else {
            return nil
        }

        return BleDeviceCandidate(
            id: savedId,
            name: UserDefaults.standard.string(forKey: Self.udPeripheralNameKey),
            rssi: nil,
            lastSeen: nil
        )
    }
    
    private var otherSensors: [BleDeviceCandidate] {
        imuController.candidates.filter { $0.id != savedSensor?.id }
    }
    
    var body: some View {
        VStack(spacing: 6){
            HStack {
                scanButton
                Spacer()
                dismissbutton
            }
            .padding(12)
            
            //controlIds
            
            
            
            ForEach(otherSensors, id: \.id) { c in
                deviceRow(c: c)
            }
            .padding(.bottom, 20)
            
            Spacer()
            
            savedHeader
            
            if let savedSensor {
                deviceRow(c: savedSensor)
                    .padding(.bottom, 20)
            } else {
                Text("No Sensor Saved")
                    .font(.headline)
                    .foregroundStyle(.secondary)
                    .padding(12)
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                    .padding(.bottom, 20)
            }
                
        }
        .frame(minWidth: 420, minHeight: 320)
        .onAppear {
            isSpinning = (imuController.connection == .scanning)
        }
        .onChange(of: imuController.connection) { _, newValue in
            isSpinning = (newValue == .scanning)
        }
    }
    
    @ViewBuilder
    private var scanButton: some View {
        Button {
                imuController.scan()
            } label: {
                if isSpinning {
                    ProgressView()
                        .padding(8)
                        .controlSize(.small)
                    
                } else {
                    Image(systemName: "arrow.trianglehead.2.clockwise")
                        .padding(8)
                }
                    
            }
            .buttonStyle(.plain)
            .disabled(isSpinning)
    }
    
    
    @ViewBuilder
    private var dismissbutton: some View {
        Button { dismiss() } label: {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .semibold))
                .padding(8)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
    
    @ViewBuilder
    private var controlIds: some View {
        if let savedIdString = UserDefaults.standard.string(forKey: Self.udPeripheralUUIDKey){
            Text("saved id: \(savedIdString)")
        } else {
            Text("no id saved")
        }
        
        if let savedName = UserDefaults.standard.string(forKey: Self.udPeripheralNameKey){
            Text("saved name: \(savedName)")
        } else {
            Text("no name saved")
        }
        
        Text("selected id: \(String(describing: imuController.selectedId))")
    }
    
    @ViewBuilder
    private var savedHeader: some View {
        HStack {
                Text("Saved")
                    .font(.headline)
                Spacer()
            }
        .padding(.horizontal)
        .padding(.leading, 6)
    }
    
    @ViewBuilder
    private func deviceRow(c: BleDeviceCandidate?) -> some View {
        if let c {
            let isConnected =
                imuController.connection == .connected &&
                imuController.selectedId == c.id
            VStack(alignment: .leading, spacing: 8) {
                ZStack{
                    HStack(spacing: 0) {
                        Text(c.name ?? "???").font(.headline)
                        let isSavedDevice = savedSensor?.id == c.id
                        
                        if isSavedDevice {
                            Menu {
                                if isConnected {
                                    Button("Disconnect", systemImage: "wifi.slash") { imuController.disconnect() }
                                }
                                Divider()
                                
                                Button("Forget Device", role: .destructive) { imuController.forgetDevice() }
                            } label: {
                                Image(systemName: "ellipsis")
                                    .font(.system(size: 14, weight: .bold))
                                    .frame(width: 36, height: 36)
                                    .padding(.leading, 16)
                                    .offset(y: 30)
                                    .glassEffect(.regular.interactive(), in: .circle)
                            }
                            .rotationEffect(.degrees(90))
                            .menuStyle(.borderlessButton)
                            .menuIndicator(.hidden)
                            .glassEffect(.regular.interactive(), in: .circle)
                        }
                           
                        
                        Spacer()
                    }
                    .padding(12)
                    
                    HStack {
                        Spacer()
                        if imuController.candidates.contains(where: { $0.id == c.id }){
                            Button {
                                imuController.connectDevice(id: c.id)
                            } label: {
                                Text(isConnected ? "Connected" : "Connect")
                                    .font(.system(size: 12, weight: .medium))
                                    .padding(.vertical, 8)
                                    .padding(.horizontal, 10)
                                    .glassEffect(.regular.interactive(), in: .capsule)
                                    .contentShape(Rectangle())
                            }
                            .disabled(imuController.selectedId != nil || isConnected)
                            .buttonStyle(.plain)
                            .padding(.trailing, 16)
                    }
                    }
                }
                .background(Color(nsColor: .controlBackgroundColor))
            }
            .background {
                RoundedRectangle(cornerRadius: isConnected ? 12 : 50, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            }
            .overlay {
                RoundedRectangle(cornerRadius: isConnected ? 12 : 50, style: .continuous)
                    .stroke(Color.primary.opacity(0.12))
            }
            .clipShape(RoundedRectangle(cornerRadius: isConnected ? 12 : 50, style: .continuous))
            .padding(.horizontal)
            .padding(.vertical, 8)
        } else {
            EmptyView()
        }
    }
    
    
}
