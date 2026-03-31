//
//  AppServices.swift
//  Bounce Companion
//
//  Created by Moose  on 06.03.26.
//

import Foundation

@MainActor
final class AppServices {
    let db: AppDatabase
    let ble: BleEventStream
    let storage: ImuStorage
    let coordinator: ImuCoordinator
    let recordingController: ImuRecordingController

    init(db: AppDatabase) {
        self.db = db
        self.ble = BleEventStream()
        self.storage = ImuStorage(db: db)
        self.coordinator = ImuCoordinator(ble: ble, storage: storage)
        self.recordingController = ImuRecordingController(coordinator: coordinator)
    }
}
