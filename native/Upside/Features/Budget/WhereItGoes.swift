import SwiftUI

/// Trends' "Where it goes": last month as shares of take-home pay. Needs,
/// wants and saved against the 50/30/20 guide; food eaten out against
/// groceries (with the published typical share); and each everyday
/// category against your own usual share.
struct WhereItGoesSection: View {
    @Environment(BudgetStore.self) private var store
    let month: Date

    var body: some View {
        let split = store.takeHomeSplit(in: month)
        if split.income > 0 {
            Section {
                TakeHomeSplitBar(split: split)
                food
                ForEach(rows(split.income), id: \.category.id) { row in
                    NavigationLink(value: Route.category(row.category.id, month)) {
                        AmountRow {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(row.category.name)
                                Text(row.usual.map { "usually \(Self.percent($0))" } ?? store.kind(of: row.category).label)
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                        } amount: {
                            Text(Self.percent(row.now)).monospacedDigit()
                                .foregroundStyle(row.usual.map { row.now > $0 * 1.15 && row.now - $0 > 0.01 } == true
                                                 ? Theme.warning : Color.primary)
                        }
                    }
                }
            } header: {
                Text("Where it goes in \(month.formatted(.dateTime.month(.wide)))")
            } footer: {
                Text("Shares of take-home pay. Trips are left out. Tap a category to count it as a need or a want.")
            }
        }
    }

    @ViewBuilder private var food: some View {
        let food = store.foodSplit(in: month)
        if let out = food.out {
            VStack(alignment: .leading, spacing: 6) {
                AmountRow {
                    Text("Food eaten out")
                } amount: {
                    Text(Self.percent(out)).monospacedDigit()
                }
                TypicalShareBar(value: out, mark: Benchmarks.eatingOutShare, color: .orange)
                Text("\(Money.short(food.eatingOut)) eating out · \(Money.short(food.groceries)) groceries. Typical: about \(Self.percent(Benchmarks.eatingOutShare)) (\(Benchmarks.eatingOutSource)).")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
        }
    }

    private struct Row { var category: Category; var now: Double; var usual: Double? }

    private func rows(_ income: Cents) -> [Row] {
        store.categoryAmounts(in: month)
            .compactMap { id, amount -> Row? in
                guard let c = store.category(id), c.group != "Bills",
                      let share = store.incomeShare(id, in: month) else { return nil }
                return Row(category: c, now: share.now, usual: share.usual)
            }
            .sorted { $0.now > $1.now }
            .prefix(6).map { $0 }
    }

    static func percent(_ share: Double) -> String {
        share < 0.01 && share > 0 ? "<1%" : "\(Int((share * 100).rounded()))%"
    }
}

/// Needs · wants · saved as one bar, with the 50/30/20 guide under it.
private struct TakeHomeSplitBar: View {
    let split: BudgetStore.TakeHomeSplit

    struct Part: Identifiable {
        var name: String
        var amount: Cents
        var color: Color
        var guide: Double
        var id: String { name }
    }

    var body: some View {
        let parts = [
            Part(name: "Needs", amount: split.needs, color: .blue, guide: Benchmarks.guide.needs),
            Part(name: "Wants", amount: split.wants, color: .orange, guide: Benchmarks.guide.wants),
            Part(name: "Saved", amount: split.saved, color: Theme.accent, guide: Benchmarks.guide.saved),
        ]
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                let total = max(split.income, parts.reduce(0) { $0 + $1.amount }, 1)
                HStack(spacing: 2) {
                    ForEach(parts) { part in
                        if part.amount > 0 {
                            part.color.frame(width: max(2, geo.size.width * CGFloat(part.amount) / CGFloat(total) - 2))
                        }
                    }
                    Spacer(minLength: 0)
                }
                .clipShape(Capsule())
            }
            .frame(height: 10)
            .background(Color(.systemFill), in: Capsule())
            ForEach(parts) { part in
                AmountRow {
                    Label { Text(part.name) } icon: { Circle().fill(part.color).frame(width: 8, height: 8) }
                } amount: {
                    Text("\(split.share(part.amount).map(WhereItGoesSection.percent) ?? "—") · guide \(WhereItGoesSection.percent(part.guide))")
                        .monospacedDigit()
                }
                .font(.subheadline)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// A share as a thin bar with a tick at the typical value.
private struct TypicalShareBar: View {
    let value: Double
    let mark: Double
    let color: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(.systemFill))
                Capsule().fill(color).frame(width: geo.size.width * min(1, value))
                Rectangle().fill(Color.primary).frame(width: 2, height: 12)
                    .offset(x: geo.size.width * mark - 1)
            }
        }
        .frame(height: 8)
    }
}
