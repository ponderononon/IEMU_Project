//
//  Summarize.swift
//  Bounce Companion
//
//  Created by Moose  on 24.03.26.
//

import Foundation

struct SeriesSummary: Identifiable {
    let name: String
    let unit: String
    let count: Int
    let min: Double
    let max: Double
    let mean: Double

    var id: String { name }
}

func summarize(points: [ChartPoint], name: String, unit: String) -> SeriesSummary {
    guard !points.isEmpty else {
        return SeriesSummary(
            name: name,
            unit: unit,
            count: 0,
            min: 0,
            max: 0,
            mean: 0
        )
    }

    let ys = points.map(\.y)
    let minValue = ys.min() ?? 0
    let maxValue = ys.max() ?? 0
    let meanValue = ys.reduce(0, +) / Double(ys.count)

    return SeriesSummary(
        name: name,
        unit: unit,
        count: ys.count,
        min: minValue,
        max: maxValue,
        mean: meanValue
    )
}

extension ImuChartBundle {
    var summaries: [SeriesSummary] {
        [
            summarize(points: ax, name: "ax", unit: "g"),
            summarize(points: ay, name: "ay", unit: "g"),
            summarize(points: az, name: "az", unit: "g"),

            summarize(points: gx, name: "gx", unit: "dps"),
            summarize(points: gy, name: "gy", unit: "dps"),
            summarize(points: gz, name: "gz", unit: "dps"),

            summarize(points: axLin, name: "ax lin", unit: "g"),
            summarize(points: ayLin, name: "ay lin", unit: "g"),
            summarize(points: azLin, name: "az lin", unit: "g"),

            summarize(points: roll, name: "roll", unit: "deg"),
            summarize(points: pitch, name: "pitch", unit: "deg"),
            summarize(points: yaw, name: "yaw", unit: "deg")
        ]
    }
}
