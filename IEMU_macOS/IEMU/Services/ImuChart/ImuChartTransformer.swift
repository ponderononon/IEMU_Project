//
//  ImuChartTransformer.swift
//  Bounce Companion
//
//  Created by Moose  on 24.03.26.
//

import Foundation

struct ImuChartTransformer {
    var targetPointsPerSeries: Int = 1200

    func makeBundle(from rows: [ImuChartRow]) -> ImuChartBundle {
        guard let firstRow = rows.first else {
            return .empty
        }

        var cfg = MahonyConfiguration()
        cfg.kp = 0.2
        cfg.ki = 0.01
        cfg.gravityMagnitude = 1.0
        cfg.accelTrustErrorFull = 0.08
        cfg.accelTrustErrorZero = 0.35
        cfg.jerkTrustZero = 8.0
        cfg.stationaryGyroThreshold = 0.08
        cfg.stationaryAccelError = 0.03
        cfg.maxBias = 0.3

        let ahrs = MahonyAHRS(config: cfg)

        let firstTsUs = firstRow.tsUs
        var previousTsUs: Int64?

        var ax: [ChartPoint] = []
        var ay: [ChartPoint] = []
        var az: [ChartPoint] = []

        var gx: [ChartPoint] = []
        var gy: [ChartPoint] = []
        var gz: [ChartPoint] = []

        var axLin: [ChartPoint] = []
        var ayLin: [ChartPoint] = []
        var azLin: [ChartPoint] = []

        var roll: [ChartPoint] = []
        var pitch: [ChartPoint] = []
        var yaw: [ChartPoint] = []

        ax.reserveCapacity(rows.count)
        ay.reserveCapacity(rows.count)
        az.reserveCapacity(rows.count)

        gx.reserveCapacity(rows.count)
        gy.reserveCapacity(rows.count)
        gz.reserveCapacity(rows.count)

        axLin.reserveCapacity(rows.count)
        ayLin.reserveCapacity(rows.count)
        azLin.reserveCapacity(rows.count)

        roll.reserveCapacity(rows.count)
        pitch.reserveCapacity(rows.count)
        yaw.reserveCapacity(rows.count)

        for row in rows {
            let t = Double(row.tsUs - firstTsUs) / 1_000_000.0

            let accScaleMgPerLSB = row.accScale ?? 0.488
            let gyroScaleMdpsPerLSB = row.gyroScale ?? 70.0

            // Raw accel -> g
            let axG = Double(row.ax) * accScaleMgPerLSB / 1000.0
            let ayG = Double(row.ay) * accScaleMgPerLSB / 1000.0
            let azG = Double(row.az) * accScaleMgPerLSB / 1000.0

            // Gyro bias stored in raw counts -> subtract before scaling
            let gxRawCorrected = Double(row.gx) - (row.gyroBiasX ?? 0.0)
            let gyRawCorrected = Double(row.gy) - (row.gyroBiasY ?? 0.0)
            let gzRawCorrected = Double(row.gz) - (row.gyroBiasZ ?? 0.0)

            // Corrected gyro -> dps
            let gxDps = gxRawCorrected * gyroScaleMdpsPerLSB / 1000.0
            let gyDps = gyRawCorrected * gyroScaleMdpsPerLSB / 1000.0
            let gzDps = gzRawCorrected * gyroScaleMdpsPerLSB / 1000.0

            let dt: Double
            if let prev = previousTsUs {
                dt = max(Double(row.tsUs - prev) / 1_000_000.0, 1e-6)
            } else if let odrHz = row.odrHz, odrHz > 0 {
                dt = 1.0 / Double(odrHz)
            } else {
                dt = 1.0 / 1620.0
            }
            previousTsUs = row.tsUs

            let accel = Vec3(axG, ayG, azG)
            let gyro = Vec3(
                gyDps * .pi / 180.0,
                gxDps * .pi / 180.0,
                gzDps * .pi / 180.0
            )

            ahrs.update(gyro: gyro, accel: accel, dt: dt)

            let lin = ahrs.q.linearAccelerationBodyFrame(
                measuredAccel: accel,
                gravityMagnitude: 1.0
            )

            let euler = ahrs.eulerDegrees

            ax.append(ChartPoint(t: t, y: axG))
            ay.append(ChartPoint(t: t, y: ayG))
            az.append(ChartPoint(t: t, y: azG))

            gx.append(ChartPoint(t: t, y: gxDps))
            gy.append(ChartPoint(t: t, y: gyDps))
            gz.append(ChartPoint(t: t, y: gzDps))

            axLin.append(ChartPoint(t: t, y: lin.x))
            ayLin.append(ChartPoint(t: t, y: lin.y))
            azLin.append(ChartPoint(t: t, y: lin.z))

            roll.append(ChartPoint(t: t, y: euler.roll))
            pitch.append(ChartPoint(t: t, y: euler.pitch))
            yaw.append(ChartPoint(t: t, y: euler.yaw))
        }

        return ImuChartBundle(
            trialName: firstRow.trialName,
            ax: minMaxDownsample(points: ax, targetCount: targetPointsPerSeries),
            ay: minMaxDownsample(points: ay, targetCount: targetPointsPerSeries),
            az: minMaxDownsample(points: az, targetCount: targetPointsPerSeries),

            gx: minMaxDownsample(points: gx, targetCount: targetPointsPerSeries),
            gy: minMaxDownsample(points: gy, targetCount: targetPointsPerSeries),
            gz: minMaxDownsample(points: gz, targetCount: targetPointsPerSeries),

            axLin: minMaxDownsample(points: axLin, targetCount: targetPointsPerSeries),
            ayLin: minMaxDownsample(points: ayLin, targetCount: targetPointsPerSeries),
            azLin: minMaxDownsample(points: azLin, targetCount: targetPointsPerSeries),

            roll: minMaxDownsample(points: roll, targetCount: targetPointsPerSeries),
            pitch: minMaxDownsample(points: pitch, targetCount: targetPointsPerSeries),
            yaw: minMaxDownsample(points: yaw, targetCount: targetPointsPerSeries)
        )
    }
}
