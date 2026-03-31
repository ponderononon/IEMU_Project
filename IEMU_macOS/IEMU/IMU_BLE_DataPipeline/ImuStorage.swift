//
//  ImuStorage.swift
//  Bounce Companion
//
//  Created by Moose  on 05.03.26.
//

import Foundation
import GRDB

actor ImuStorage {
    private let db: AppDatabase
    private let decoder = ImuFrameDecoder()

    private var recordingId: Int64?
    private var lastSeq: UInt32?
    
    private var statsSampleCount: Int = 0
    private var statsMinTsUs: Int64?
    private var statsMaxTsUs: Int64?
    
    private var pending: [ImuSampleRow] = []
    private let flushThreshold: Int

    init(db: AppDatabase, flushThreshold: Int = 2000) {
        self.db = db
        self.flushThreshold = flushThreshold
    }

    // MARK: - Session

    func begin(trialId: Int64, sensorId: String) async throws -> Int64 {
        let newId = try await db.createImuRecording(trialId: trialId, sensorId: sensorId, startSeq: 0)
        recordingId = newId
        lastSeq = nil
        pending.removeAll(keepingCapacity: true)
        statsSampleCount = 0
        statsMinTsUs = nil
        statsMaxTsUs = nil
        return newId
    }

    /// Decode + buffer + batch insert (called for every .data packet)
    func ingest(raw: Data) async {
        
        guard recordingId != nil else { return }

        let frame: ImuFrame
        do {
            frame = try decoder.decode(raw)
        } catch {
            print("Decode error:", error)
            return
        }

        guard let recId = recordingId else { return }

        if let last = lastSeq, frame.seq != last &+ 1 {
            print("IMU GAP: expected \(last &+ 1) got \(frame.seq)")
        }
        lastSeq = frame.seq

        let seq64 = Int64(frame.seq)
        
        for s in frame.samples {
            let ts = Int64(s.ts_us)
            statsSampleCount += 1
            if let minV = statsMinTsUs { statsMinTsUs = min(minV, ts) } else { statsMinTsUs = ts }
            if let maxV = statsMaxTsUs { statsMaxTsUs = max(maxV, ts) } else { statsMaxTsUs = ts }
            
            pending.append(ImuSampleRow(
                id: nil,
                recordingId: recId,
                seq: seq64,
                ts_us: ts,
                ax: s.ax, ay: s.ay, az: s.az,
                gx: s.gx, gy: s.gy, gz: s.gz
            ))
        }

        if pending.count >= flushThreshold {
            do { try await flush() }
            catch { print("Flush error:", error) }
        }
    }

    /// Finalize recording: flush + update endSeq + clear session
    func finish(finalSeq: UInt32?) async throws {
        guard let recId = recordingId else { return }

        try await flush()
        
        let endSeq64: Int64? = finalSeq.map { Int64($0) } ?? lastSeq.map { Int64($0) }
        try await db.finishImuRecording(recordingId: recId,
                                        endSeq: endSeq64,
                                        endDate: Date(),
                                        sampleCount: statsSampleCount,
                                        minTsUs: statsMinTsUs,
                                        maxTsUs: statsMaxTsUs)

        // Optional debug
        Task { [db, recId] in
            await db.debugPrintLatestSamples(limit: 20, recordingId: recId)
        }
        
        print("sample count: \(statsSampleCount)")

        // close session
        recordingId = nil
        lastSeq = nil
        pending.removeAll(keepingCapacity: true)
        statsSampleCount = 0
        statsMinTsUs = nil
        statsMaxTsUs = nil
    }

    func flush() async throws {
        guard !pending.isEmpty else { return }
        let batch = pending
        pending.removeAll(keepingCapacity: true)

        try await db.insertImuSamples(batch)
    }

    // Useful for coordinator/UI logging
    func currentRecordingId() -> Int64? { recordingId }
}
