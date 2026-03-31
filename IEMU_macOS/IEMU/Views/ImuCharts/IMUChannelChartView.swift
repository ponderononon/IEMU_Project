//
//  SignalChartView.swift
//  Bounce Companion
//
//  Created by Moose  on 24.03.26.
//

import SwiftUI
import Charts

struct IMUChannelChartView: View {
    let title: String
    let unit: String
    let points: [ChartPoint]
    let lineColor: Color?
    let yDomain: ClosedRange<Double>?
    
    init(title: String, unit: String, points: [ChartPoint], lineColor: Color? = nil, yDomain: ClosedRange<Double>? = nil) {
        self.title = title
        self.unit = unit
        self.points = points
        self.lineColor = lineColor
        self.yDomain = yDomain
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.secondary)

            Chart(points) { point in
                LineMark(
                    x: .value("Time", point.t),
                    y: .value(title, point.y)
                )
                .interpolationMethod(.linear)
                .foregroundStyle(lineColor ?? .primary)
            }
            .chartXAxisLabel("s")
            .chartYAxisLabel(unit)
            .modifier(OptionalYScale(domain: yDomain))
            .frame(minHeight: 180)
            .frame(minWidth: 180)
        }
        .padding(10)
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

private struct OptionalYScale: ViewModifier {
    let domain: ClosedRange<Double>?

    func body(content: Content) -> some View {
        if let domain {
            content.chartYScale(domain: domain)
        } else {
            content
        }
    }
}

func sharedYDomain(for charts: [ChartConfig], paddingFraction: Double = 0.1) -> ClosedRange<Double>? {
    let values = charts.flatMap { $0.points.map(\.y) }
    guard let minValue = values.min(), let maxValue = values.max() else {
        return nil
    }

    let paddedMin: Double
    let paddedMax: Double
    
    if minValue == maxValue {
        let pad = max(abs(minValue) * 0.1, 1.0)
        paddedMin = minValue - pad
                paddedMax = maxValue + pad
        //return (minValue - pad)...(maxValue + pad)
    } else {
        let span = maxValue - minValue
        let pad = span * paddingFraction
        paddedMin = minValue - pad
        paddedMax = maxValue + pad
    }

    return min(paddedMin, -1.0)...max(paddedMax, 1.0)
    //return (minValue - pad)...(maxValue + pad)
}

struct ChartConfig: Identifiable {
    let id = UUID()
    let title: String
    let unit: String
    let points: [ChartPoint]
}

struct ChartSectionView<Actions: View>: View {
    let sectionTitle: String
    let charts: [ChartConfig]
    @ViewBuilder let actions: Actions

    init(
        sectionTitle: String,
        charts: [ChartConfig],
        @ViewBuilder actions: () -> Actions
    ) {
        self.sectionTitle = sectionTitle
        self.charts = charts
        self.actions = actions()
    }

    private var yDomain: ClosedRange<Double>? {
            sharedYDomain(for: charts)
        }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(sectionTitle)
                    .font(.title2)
                    .fontWeight(.semibold)

                Spacer()

                actions
            }

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12),
                    GridItem(.flexible(), spacing: 12)
                ],
                spacing: 12
            ) {
                ForEach(charts) { chart in
                    IMUChannelChartView(
                        title: chart.title,
                        unit: chart.unit,
                        points: chart.points,
                        yDomain: yDomain
                    )
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(.windowBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(.quaternary, lineWidth: 1)
        )
        .padding(.horizontal)
        .padding(.vertical, 8)
    }
}

enum AccelerationDisplayMode: String, CaseIterable, Identifiable {
    case raw
    case linear

    var id: String { rawValue }

    var label: String {
        switch self {
        case .raw: return "Acceleration Raw"
        case .linear: return "Acceleration Gravity-Removed"
        }
    }
    
    var buttonLabel: String {
        switch self {
        case .raw: return "Show g adjusted"
        case .linear: return "Show raw"
        }
    }
}

struct ImuGridChartsView: View {
    let bundle: ImuChartBundle

    @State private var accelerationMode: AccelerationDisplayMode = .raw
    
    private let columns: [GridItem] = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        
        ScrollView {
            //LazyVGrid(columns: columns, spacing: 12) {
            VStack(spacing: 20) {
                ChartSectionView(
                    sectionTitle: accelerationMode.label,
                        charts:
                            accelerationCharts(for: bundle)
                    ) {
                        Button {
                            withAnimation {
                                if accelerationMode == .raw {
                                    accelerationMode = .linear
                                } else {
                                    accelerationMode = .raw
                                }
                            }
                        } label: {
                            Text(accelerationMode.buttonLabel)
                                .font(.system(size: 12, weight: .medium))
                                .padding(.vertical, 8)
                                .padding(.horizontal, 10)
                                .background {
                                    RoundedRectangle(cornerRadius: 50, style: .continuous)
                                        .fill(Color(nsColor: .controlBackgroundColor))
                                }
                                .overlay {
                                    RoundedRectangle(cornerRadius: 50, style: .continuous)
                                        .stroke(Color.primary.opacity(0.12))
                                }
                                .clipShape(RoundedRectangle(cornerRadius: 50, style: .continuous))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                
                ChartSectionView(
                        sectionTitle: "Gyro Raw",
                        charts: [
                            ChartConfig(title: "X-Axis", unit: "dps", points: bundle.gx),
                            ChartConfig(title: "Y-Axis", unit: "dps", points: bundle.gy),
                            ChartConfig(title: "Z-Axis", unit: "dps", points: bundle.gz)
                        ]
                    ) {
                        
                    }
                
                ChartSectionView(
                        sectionTitle: "Orientation",
                        charts: [
                            ChartConfig(title: "Pitch", unit: "deg", points: bundle.pitch),
                            ChartConfig(title: "Roll", unit: "deg", points: bundle.roll),
                            ChartConfig(title: "Yaw", unit: "deg", points: bundle.yaw)
                        ]
                    ) {
                    }
            }
            .padding()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

    }
    
    private func accelerationCharts(for bundle: ImuChartBundle) -> [ChartConfig] {
        switch accelerationMode {
        case .raw:
            return [
                ChartConfig(title: "X-Axis", unit: "g", points: bundle.ax),
                ChartConfig(title: "Y-Axis", unit: "g", points: bundle.ay),
                ChartConfig(title: "Z-Axis", unit: "g", points: bundle.az)
            ]
        case .linear:
            return [
                ChartConfig(title: "X-Axis", unit: "g", points: bundle.axLin),
                ChartConfig(title: "Y-Axis", unit: "g", points: bundle.ayLin),
                ChartConfig(title: "Z-Axis", unit: "g", points: bundle.azLin)
            ]
        }
    }
}
