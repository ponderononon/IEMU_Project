//
//  DataOverviewView.swift
//  Bounce Companion
//
//  Created by Moose  on 02.02.26.
//

import SwiftUI

struct TrialSheetItem: Identifiable {
    var id: Int64
}

struct MainDataView: View {
    @State private var vm: MainDataViewModel
    @State private var expanded = Set<Int64>()

    @State private var exportRequest: ExportRequest? = nil
    
    @State private var trialToShow: TrialSheetItem? = nil
    
    init(appDatabase: AppDatabase) {
        _vm = State(initialValue: MainDataViewModel(appDatabase: appDatabase))
    }
    
    var body: some View {
        MainDataContent(
            state: vm.state,
            expanded: $expanded,
            onRequestExport: { participantId in
                exportRequest = ExportRequest(
                    preselectedParticipantIDs: vm.initialExportSelection(tappedParticipantID: participantId)
                )
            },
            addParticipantToDb: { name in
               await vm.addParticipant(name: name)
            },
            deleteParticipantsFromDB: { participantIDs, trialIDs in
                await vm.deleteSelection(participantIDs: participantIDs, trialIDs: trialIDs)
            },
            trialToShow: $trialToShow
        )
        .navigationTitle("Participants")
        .sheet(item: $exportRequest) { request in
            ExportContent(
                participants: vm.loadedParticipants,
                initialSelectedParticipantIDs: request.preselectedParticipantIDs,
                showSheet: Binding(
                    get: { exportRequest != nil },
                    set: { if !$0 { exportRequest = nil } }
                ),
                export: { selectedIDs in
                    print("MainDataView closure ids:", selectedIDs)
                    print("closure object request ids at build time:", request.preselectedParticipantIDs)
                    return try await vm.exportParticipants(selectedIDs: selectedIDs)
                    }
            )
        }
        .sheet(item: $trialToShow, onDismiss: {
            trialToShow = nil
        }) { item in
            ImuChartsScreen(
                trialId: item.id,
                db: vm.appDatabase
            )
        }
        /*.onAppear {
            Task {
              let calibration = try await vm.showCalibration(sessionId: 45)
                print(calibration)
            }
        }
         */
    }
}


/*
 ExportButtonView.id
 -> action(id)
 -> onRequestExport(participantId)
 -> vm.initialExportSelection(for: participantId)
 */
struct ExportRequest: Identifiable {
    let id = UUID()
    let preselectedParticipantIDs: Set<Int64>
}
