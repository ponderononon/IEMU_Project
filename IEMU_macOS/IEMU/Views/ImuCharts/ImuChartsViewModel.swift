//
//  ImuChartsViewModel.swift
//  Bounce Companion
//
//  Created by Moose  on 24.03.26.
//

import Foundation
import SwiftUI
import Observation
import GRDB

@Observable
@MainActor
final class ImuChartsViewModel {
    var bundle: ImuChartBundle = .empty
    var isLoading = false
    var errorMessage: String?
    
    var trial: Trial?
    var participantName: String?
    var odrHz: Int?
    
    private let db: AppDatabase
    private let transformer: ImuChartTransformer

    @ObservationIgnored private var cancellable: AnyDatabaseCancellable?

    init(
        db: AppDatabase,
        transformer: ImuChartTransformer = ImuChartTransformer(targetPointsPerSeries: 1200),
        trialId: Int64
    ) {
        self.db = db
        self.transformer = transformer
        observe(trialId: trialId)
    }
    
    private func observe(trialId: Int64) {
        cancellable = db.observeRecentTrialBundle(
            trialId: trialId,
            sampleLimit: 50,
            onError: { print("RecentTrial observation error:", $0) },
            onChange: { [weak self] t, name, odrHz, samples in
                self?.trial = t
                self?.participantName = name
                self?.odrHz = odrHz
            }
        )
    }

    func load(trialId: Int64) async {
        isLoading = true
        errorMessage = nil

        do {
            print("Loading recordingId =", trialId)
            let rows = try await db.fetchChartRows(trialId: trialId)
            print("Fetched row count =", rows.count)
            
            bundle = transformer.makeBundle(from: rows)
            print("Bundle ax count =", bundle.ax.count)
            print("Bundle roll count =", bundle.roll.count)
            
            self.bundle = bundle
        } catch {
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }
}
