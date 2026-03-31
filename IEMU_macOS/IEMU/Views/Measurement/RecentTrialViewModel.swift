//
//  RecentTrialViewModel.swift
//  Bounce Companion
//
//  Created by Moose  on 04.03.26.
//

import Foundation
import Observation
import GRDB

@Observable
@MainActor
final class RecentTrialViewModel {
    var trial: Trial?
    var participantName: String?
    var odrHz: Int?
    var lastSamples: [ImuSampleRow] = []
    
    private let appDatabase: AppDatabase
    @ObservationIgnored private var cancellable: AnyDatabaseCancellable?

    init(appDatabase: AppDatabase, trialId: Int64) {
        self.appDatabase = appDatabase
        observe(trialId: trialId)
    }

    private func observe(trialId: Int64) {
        cancellable = appDatabase.observeRecentTrialBundle(
            trialId: trialId,
            sampleLimit: 50,
            onError: { print("RecentTrial observation error:", $0) },
            onChange: { [weak self] t, name, odrHz, samples in
                self?.trial = t
                self?.participantName = name
                self?.odrHz = odrHz
                self?.lastSamples = samples
            }
        )
    }
}
