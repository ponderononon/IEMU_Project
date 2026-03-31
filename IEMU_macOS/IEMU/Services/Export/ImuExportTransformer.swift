//
//  ImuExportTransformer.swift
//  Bounce Companion
//
//  Created by Moose  on 15.03.26.
//

struct ImuExportTransformer {
    func makeCsvRows(from rawRows: [ImuExportRow]) -> [ImuCsvRow] {
            var result: [ImuCsvRow] = []
            result.reserveCapacity(rawRows.count)

            var currentRecordingId: Int64?
            var firstTsForRecording: Int64 = 0
            var previousTsUs: Int64?
        
            var cfg = MahonyConfiguration()
            cfg.kp = 0.2
            cfg.ki = 0.01
            cfg.gravityMagnitude = 1.0   // because accel below is converted to g
            cfg.accelTrustErrorFull = 0.08
            cfg.accelTrustErrorZero = 0.35
            cfg.jerkTrustZero = 8.0      // in g/s now, retune as needed
            cfg.stationaryGyroThreshold = 0.08
            cfg.stationaryAccelError = 0.03
            cfg.maxBias = 0.3

            let ahrs = MahonyAHRS(config: cfg)

            for row in rawRows {
                if row.recordingId != currentRecordingId {
                    currentRecordingId = row.recordingId
                    firstTsForRecording = row.tsUs
                    previousTsUs = nil
                    ahrs.reset()
                }

                let accScaleMgPerLSB = row.accScale ?? 0.488
                let gyroScaleMdpsPerLSB = row.gyroScale ?? 70.0
                
                // Raw -> physical units
                    let axG = Double(row.ax) * accScaleMgPerLSB / 1000.0
                    let ayG = Double(row.ay) * accScaleMgPerLSB / 1000.0
                    let azG = Double(row.az) * accScaleMgPerLSB / 1000.0

                    // as row.gyro and  row.gyroBias are both raw values, correct first
                    let gxRawCorrected = Double(row.gx) - (row.gyroBiasRawX ?? 0.0)
                    let gyRawCorrected = Double(row.gy) - (row.gyroBiasRawY ?? 0.0)
                    let gzRawCorrected = Double(row.gz) - (row.gyroBiasRawZ ?? 0.0)

                    // then transform from raw to dps
                    let gxDps = gxRawCorrected * gyroScaleMdpsPerLSB / 1000.0
                    let gyDps = gyRawCorrected * gyroScaleMdpsPerLSB / 1000.0
                    let gzDps = gzRawCorrected * gyroScaleMdpsPerLSB / 1000.0

                    let gyroRad = Vec3(
                        gyDps * .pi / 180.0,
                        gxDps * .pi / 180.0,
                        gzDps * .pi / 180.0
                    )

                    let accelG = Vec3(axG, ayG, azG)

                    let dt: Double
                    if let prev = previousTsUs {
                        dt = max(Double(row.tsUs - prev) / 1_000_000.0, 1e-6)
                    } else if let odrHz = row.odrHz, odrHz > 0 {
                        dt = 1.0 / Double(odrHz)
                    } else {
                        dt = 1.0 / 1620.0
                    }
                    previousTsUs = row.tsUs

                    ahrs.update(gyro: gyroRad, accel: accelG, dt: dt)

                    let linBody = ahrs.q.linearAccelerationBodyFrame(
                        measuredAccel: accelG,
                        gravityMagnitude: 1.0
                    )

                    let euler = ahrs.eulerDegrees

                result.append(
                    ImuCsvRow(
                        participantId: row.participantId,
                        participantName: row.participantName,
                        trialName: row.trialName,
                        tUsRelative: row.tsUs - firstTsForRecording,
                        axG: axG,
                        ayG: ayG,
                        azG: azG,
                        
                        gxDps: gxDps,
                        gyDps: gyDps,
                        gzDps: gzDps,
                        
                        axLinG: linBody.x,
                        ayLinG: linBody.y,
                        azLinG: linBody.z,

                        rollDeg: euler.roll,
                        pitchDeg: euler.pitch,
                        yawDeg: euler.yaw
                    )
                )
            }

            return result
        }
}
