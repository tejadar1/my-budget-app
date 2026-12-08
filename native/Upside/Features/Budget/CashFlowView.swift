import SwiftUI

/// Where the money came from and where it went, as a flow: income on the
/// left; each kind of spending, saving and what's left on the right.
struct CashFlowView: View {
    @Environment(BudgetStore.self) private var store
    @State var period: CashFlowPeriod = .lastMonth

    var body: some View {
        let flow = store.cashFlow(store.months(for: period))
        List {
            Section {
                Picker("Period", selection: $period) {
                    ForEach(CashFlowPeriod.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())

            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(Money.short(flow.income)).heroNumber(36)
                    Text("came in · \(Money.short(flow.spent)) spent · \(Money.short(flow.saved)) saved")
                        .foregroundStyle(.secondary)
                    if let rate = flow.savingsRate {
                        Text("You saved \(Int((rate * 100).rounded()))% of what came in")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(rate > 0 ? Theme.accent : Color.secondary)
                    }
                }
                .padding(.vertical, 4)
                if flow.total > 0 {
                    FlowDiagram(flow: flow)
                        .padding(.vertical, 8)
                }
            } footer: {
                if flow.leftOver < 0 {
                    Text("\(Money.short(-flow.leftOver)) more went out than came in. It came from savings, cards or money left from before.")
                } else if period == .thisMonth {
                    Text("This month isn't over: more will come in and go out.")
                }
            }

            if flow.total > 0 {
                Section {
                    ForEach(Array(flow.uses.enumerated()), id: \.element.id) { index, use in
                        let row = HStack(spacing: 10) {
                            Circle().fill(FlowDiagram.color(use, index: index)).frame(width: 10, height: 10)
                            Text(use.name)
                            Spacer()
                            Text(Money.short(use.amount)).monospacedDigit()
                            if flow.income > 0 {
                                Text("\(Int((Double(use.amount) / Double(flow.income) * 100).rounded()))%")
                                    .font(.footnote).monospacedDigit().foregroundStyle(.secondary)
                                    .frame(minWidth: 38, alignment: .trailing)
                            }
                        }
                        if let id = use.categoryId, let month = flow.months.last {
                            NavigationLink(value: Route.category(id, month)) { row }
                        } else {
                            row
                        }
                    }
                } header: {
                    Text("Where it went")
                } footer: {
                    if flow.income > 0 { Text("Shares are of what came in.") }
                }
            }
        }
        .overlay {
            if flow.total == 0 {
                ContentUnavailableView("Nothing yet", systemImage: "arrow.left.arrow.right",
                                       description: Text("Money in and out shows here once your bank sends it."))
            }
        }
        .navigationTitle("Cash flow")
    }
}

/// The flow itself: a bar per source on the left, a bar per use on the
/// right, and bands between them as wide as the money they carry.
struct FlowDiagram: View {
    let flow: CashFlow
    /// Room for each label on the right, on top of the band's own height.
    private let slot: CGFloat = 34
    private let money: CGFloat = 220
    private let bar: CGFloat = 10

    static let spendingColors: [Color] = [.blue, .orange, .purple, .teal, .pink, .indigo]

    static func color(_ flow: CashFlow.Flow, index: Int) -> Color {
        switch flow.kind {
        case .income: return Theme.accent
        case .shortfall: return Theme.over
        case .saved: return Theme.accent
        case .leftOver: return .mint
        case .spending:
            return flow.id == "others" || index >= spendingColors.count ? Theme.restSlice : spendingColors[index]
        }
    }

    var body: some View {
        let height = slot * CGFloat(flow.uses.count) + money
        GeometryReader { geo in
            let layout = FlowLayout(flow: flow, width: geo.size.width, slot: slot, money: money, bar: bar)
            ZStack(alignment: .topLeading) {
                Canvas { context, _ in
                    for band in layout.bands {
                        var path = Path()
                        let x0 = bar, x1 = layout.rightX
                        let mid = (x0 + x1) / 2
                        path.move(to: CGPoint(x: x0, y: band.from.lowerBound))
                        path.addCurve(to: CGPoint(x: x1, y: band.to.lowerBound),
                                      control1: CGPoint(x: mid, y: band.from.lowerBound),
                                      control2: CGPoint(x: mid, y: band.to.lowerBound))
                        path.addLine(to: CGPoint(x: x1, y: band.to.upperBound))
                        path.addCurve(to: CGPoint(x: x0, y: band.from.upperBound),
                                      control1: CGPoint(x: mid, y: band.to.upperBound),
                                      control2: CGPoint(x: mid, y: band.from.upperBound))
                        path.closeSubpath()
                        context.fill(path, with: .color(band.color.opacity(0.28)))
                    }
                    for node in layout.left {
                        context.fill(Path(roundedRect: CGRect(x: 0, y: node.range.lowerBound, width: bar,
                                                              height: max(2, node.range.upperBound - node.range.lowerBound)),
                                          cornerRadius: 3), with: .color(node.color))
                    }
                    for node in layout.right {
                        context.fill(Path(roundedRect: CGRect(x: layout.rightX, y: node.range.lowerBound, width: bar,
                                                              height: max(2, node.range.upperBound - node.range.lowerBound)),
                                          cornerRadius: 3), with: .color(node.color))
                    }
                }
                ForEach(layout.right) { node in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(node.flow.name).font(.caption.weight(.semibold)).lineLimit(1)
                        Text(Money.short(node.flow.amount)).font(.caption2).monospacedDigit().foregroundStyle(.secondary)
                    }
                    .frame(width: max(0, geo.size.width - layout.rightX - bar - 8), alignment: .leading)
                    .position(x: layout.rightX + bar + 8 + (geo.size.width - layout.rightX - bar - 8) / 2,
                              y: (node.range.lowerBound + node.range.upperBound) / 2)
                }
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Cash flow: \(Money.short(flow.income)) came in")
        .accessibilityValue(flow.uses.map { "\($0.name) \(Money.short($0.amount))" }.joined(separator: ", "))
    }

    struct Node: Identifiable {
        var flow: CashFlow.Flow
        var range: ClosedRange<CGFloat>
        var color: Color
        var id: String { flow.id }
    }

    struct Band {
        var from: ClosedRange<CGFloat>
        var to: ClosedRange<CGFloat>
        var color: Color
    }

    /// Sources stacked on the left; each use gets its own slot on the right
    /// (label room plus its share of the money); sources pour into uses in order.
    struct FlowLayout {
        var left: [Node] = []
        var right: [Node] = []
        var bands: [Band] = []
        var rightX: CGFloat

        init(flow: CashFlow, width: CGFloat, slot: CGFloat, money: CGFloat, bar: CGFloat) {
            rightX = max(bar * 3, width * 0.5 - bar)
            let total = max(1, CGFloat(flow.total))
            let scale = money / total
            let fullHeight = slot * CGFloat(flow.uses.count) + money
            // Left: stacked, centered.
            let leftHeight = CGFloat(flow.total) * scale
            var y = (fullHeight - leftHeight) / 2
            for (i, source) in flow.sources.enumerated() {
                let h = CGFloat(source.amount) * scale
                left.append(Node(flow: source, range: y...(y + h), color: FlowDiagram.color(source, index: i)))
                y += h
            }
            y = 0
            for (i, use) in flow.uses.enumerated() {
                let h = CGFloat(use.amount) * scale
                let top = y + slot / 2
                right.append(Node(flow: use, range: top...(top + h), color: FlowDiagram.color(use, index: i)))
                y += slot + h
            }
            // Pour: each use takes from the sources in order.
            var sourceIndex = 0
            var sourceUsed: CGFloat = 0
            for node in right {
                var need = node.range.upperBound - node.range.lowerBound
                var at = node.range.lowerBound
                while need > 0.01, sourceIndex < left.count {
                    let source = left[sourceIndex]
                    let available = (source.range.upperBound - source.range.lowerBound) - sourceUsed
                    let take = min(need, available)
                    if take > 0 {
                        let from = source.range.lowerBound + sourceUsed
                        bands.append(Band(from: from...(from + take), to: at...(at + take),
                                          color: source.flow.kind == .shortfall ? source.color : node.color))
                    }
                    need -= take
                    at += take
                    sourceUsed += take
                    if available - take <= 0.01 { sourceIndex += 1; sourceUsed = 0 }
                }
            }
        }
    }
}
