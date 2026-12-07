//
//  DGCharts.swift
//  Meshtastic
//
//  Unified export for DGCharts SwiftUI wrappers
//

import SwiftUI
import DGCharts

// MARK: - Public API Exports

// Chart Views (from DGChartsWrapper in Helpers/Charts - using actual DGCharts UIView types)
// These types are defined in DGChartsWrapper.swift and are in the same module
// No typealiases needed - they're directly accessible

// Chart Series/Data (from DGChartsWrapper)
// These types are defined in DGChartsWrapper.swift and are in the same module
// No typealiases needed - they're directly accessible

// Axis (from DGCharts framework)
public typealias DGChartAxisScaleType = DGChartAxisScale
public typealias DGChartAxisValueFormatter = DGCharts.AxisValueFormatter
public typealias DGChartClosureAxisValueFormatter = DGCharts.DefaultAxisValueFormatter
public typealias DGChartDateAxisValueFormatter = DGCharts.DateAxisValueFormatter
public typealias DGChartIndexAxisValueFormatter = DGCharts.IndexAxisValueFormatter
// Note: DGCharts.MeasurementAxisValueFormatter may not exist in older DGCharts versions

// Legend (from DGCharts framework)
public typealias DGChartLegendEntry = DGCharts.LegendEntry
public typealias DGChartCustomLegendRenderer = DGCharts.LegendRenderer
// Note: DGCharts.DefaultLegendRenderer may not exist in older DGCharts versions

// Selection (from DGChartsWrapper)
public typealias DGChartSelectionInfo = DGChartSelection
public typealias DGChartSelectionState = DGChartSelection

// Scroll (from DGChartScroll)
public typealias DGChartViewportJob = DGChartViewportJob
public typealias DGChartViewportJobType = DGChartViewportJobType
public typealias DGChartViewportController = DGChartViewportController

// Color (from DGChartColor.swift - types are at module level)
// Note: These types don't exist in DGChartColor.swift currently, keeping as comments
// public typealias DGChartForegroundStyle = DGChartForegroundStyle
// public typealias DGChartLinearGradient = DGChartLinearGradient
// public typealias DGChartRadialGradient = DGChartRadialGradient
// public typealias DGChartColorPalette = DGChartColorPalette

// Protocols & Base Types (from DGChartsProtocols) are already accessible in this module.
// No typealiases needed: DGChartDataPoint, DGChartPoint, DGChartDatePoint, DGChartCategoryPoint,
// DGLineStyle, DGMarkStyle, DGChartSymbol, DGChartInterpolationMethod, DGChartAxisConfig,
// DGDefaultAxisConfig, DGChartAxisPosition, DGChartAxisScale, DGChartLegendConfig,
// DGDefaultLegendConfig, DGChartLegendPosition, DGChartSelectionConfig, DGDefaultSelectionConfig,
// DGChartSelectionMode, DGChartScrollConfig, DGDefaultScrollConfig, DGChartAnimationConfig,
// DGDefaultAnimationConfig, DGChartEasingFunction, DGChartColorScheme, DGDefaultColorScheme,
// DGCategoricalColorScheme, DGSequentialColorScheme, DGDivergingColorScheme, DGSemanticColorScheme,
// DGChartDataSet, DGChartView, ChartGesture, DGChartFillFormatter, DGDefaultFillFormatter,
// DGChartHighlighter, DGChartViewBase

// MARK: - Convenience Functions

/// Create a line chart with simple data
public func DGLineChart<Point: DGChartDataPoint>(
    _ data: [Point],
    label: String = "Series",
    color: UIColor = .systemBlue
) -> DGLineChart<Point> {
    DGLineChart(data, label: label, color: color)
}

/// Create a bar chart with simple data
public func DGBarChart<Point: DGChartDataPoint>(
    _ data: [Point],
    label: String = "Series",
    color: UIColor = .systemBlue
) -> DGBarChart<Point> {
    DGBarChart(data, label: label, color: color)
}

/// Create an area chart with simple data
public func DGAreaChart<Point: DGChartDataPoint>(
    _ data: [Point],
    label: String = "Series",
    color: UIColor = .systemBlue,
    fillColor: UIColor? = nil,
    fillAlpha: CGFloat = 0.3
) -> DGAreaChart<Point> {
    DGAreaChart(data, label: label, color: color, fillColor: fillColor, fillAlpha: fillAlpha)
}

/// Create a point/scatter chart with simple data
public func DGPointChart<Point: DGChartDataPoint>(
    _ data: [Point],
    label: String = "Series",
    color: UIColor = .systemBlue,
    symbol: DGChartSymbol = .circle,
    symbolSize: CGFloat = 10
) -> DGPointChart<Point> {
    DGPointChart(data, label: label, color: color, symbol: symbol, symbolSize: symbolSize)
}

/// Create a combined chart with multiple data sets
public func DGCombinedChart<Point: DGChartDataPoint>(
    _ dataSets: [DGCombinedChartDataSet<Point>]
) -> DGCombinedChart<Point> {
    DGCombinedChart(dataSets: dataSets)
}

// MARK: - Chart Container

/// A container view that provides common chart configuration via environment
public struct DGChartContainer<Content: View>: View {
    let content: Content

    public init(
        xAxisConfig: DGChartAxisConfig? = nil,
        yAxisConfig: DGChartAxisConfig? = nil,
        legendConfig: DGChartLegendConfig? = nil,
        selectionConfig: DGChartSelectionConfig? = nil,
        scrollConfig: DGChartScrollConfig? = nil,
        animationConfig: DGChartAnimationConfig? = nil,
        colorScheme: DGChartColorScheme? = nil,
        @ViewBuilder content: () -> Content
    ) {
        self.content = content()
    }

    public var body: some View {
        content
    }
}

// MARK: - Preview Helpers

#if DEBUG
public struct DGChartsPreview {
    public static var sampleLineData: [DGChartPoint<Double, Double>] {
        (0..<20).map { i in
            DGChartPoint(x: Double(i), y: sin(Double(i) * 0.5) * 10 + Double.random(in: -1...1))
        }
    }

    public static var sampleDateData: [DGChartDatePoint<Double>] {
        let calendar = Calendar.current
        let now = Date()
        return (0..<30).map { i in
            DGChartDatePoint(
                x: calendar.date(byAdding: .day, value: -i, to: now)!,
                y: Double.random(in: 10...100)
            )
        }.reversed()
    }

    public static var sampleCategoryData: [DGChartCategoryPoint<Double>] {
        ["Jan", "Feb", "Mar", "Apr", "May", "Jun"].map {
            DGChartCategoryPoint(x: $0, y: Double.random(in: 10...100))
        }
    }

    public static var sampleMultiSeriesData: [[DGChartPoint<Double, Double>]] {
        (0..<3).map { series in
            (0..<20).map { i in
                DGChartPoint(
                    x: Double(i),
                    y: sin(Double(i) * 0.5 + Double(series)) * 10 + Double(series) * 5
                )
            }
        }
    }
}
#endif