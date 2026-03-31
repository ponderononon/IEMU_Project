//
//  ImuChartPoint.swift
//  Bounce Companion
//
//  Created by Moose  on 24.03.26.
//

import Foundation

struct ChartPoint: Identifiable, Hashable {
    let t: Double
    let y: Double

    var id: Double { t }
}

struct ImuChartBundle {
    let trialName: String?

    let ax: [ChartPoint]
    let ay: [ChartPoint]
    let az: [ChartPoint]

    let gx: [ChartPoint]
    let gy: [ChartPoint]
    let gz: [ChartPoint]

    let axLin: [ChartPoint]
    let ayLin: [ChartPoint]
    let azLin: [ChartPoint]

    let roll: [ChartPoint]
    let pitch: [ChartPoint]
    let yaw: [ChartPoint]

    static let empty = ImuChartBundle(
        trialName: nil,
        ax: [], ay: [], az: [],
        gx: [], gy: [], gz: [],
        axLin: [], ayLin: [], azLin: [],
        roll: [], pitch: [], yaw: []
    )
}

func minMaxDownsample(points: [ChartPoint], targetCount: Int) -> [ChartPoint] {
    guard points.count > targetCount, targetCount >= 4 else { return points }

    let bucketCount = max(targetCount / 2, 1)
    let bucketSize = Double(points.count) / Double(bucketCount)

    var result: [ChartPoint] = []
    result.reserveCapacity(bucketCount * 2)

    for bucket in 0..<bucketCount {
        let start = Int(Double(bucket) * bucketSize)
        let end = min(Int(Double(bucket + 1) * bucketSize), points.count)

        guard start < end else { continue }

        let slice = points[start..<end]

        guard let minPoint = slice.min(by: { $0.y < $1.y }),
              let maxPoint = slice.max(by: { $0.y < $1.y }) else {
            continue
        }

        if minPoint.t <= maxPoint.t {
            result.append(minPoint)
            if minPoint.t != maxPoint.t {
                result.append(maxPoint)
            }
        } else {
            result.append(maxPoint)
            if minPoint.t != maxPoint.t {
                result.append(minPoint)
            }
        }
    }

    if let first = points.first, result.first?.t != first.t {
        result.insert(first, at: 0)
    }

    if let last = points.last, result.last?.t != last.t {
        result.append(last)
    }

    return result
}
