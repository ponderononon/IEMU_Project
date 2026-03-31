//
//  SummarizeCardView.swift
//  Bounce Companion
//
//  Created by Moose  on 24.03.26.
//

import SwiftUI

struct SeriesSummaryCardView: View {
    let summary: SeriesSummary

    private func f(_ value: Double) -> String {
        String(format: "%.4f", value)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(summary.name)
                .font(.headline)

            Text("count: \(summary.count)")
            Text("mean: \(f(summary.mean)) \(summary.unit)")
            Text("min: \(f(summary.min)) \(summary.unit)")
            Text("max: \(f(summary.max)) \(summary.unit)")
        }
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
        .padding()
        .background(.background)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct ImuSummaryGridView: View {
    let bundle: ImuChartBundle

    private let columns: [GridItem] = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(bundle.summaries) { summary in
                    SeriesSummaryCardView(summary: summary)
                }
            }
            .padding()
        }
    }
}
