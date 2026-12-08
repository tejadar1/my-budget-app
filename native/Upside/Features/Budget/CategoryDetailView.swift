import Charts
import SwiftUI

/// One category: what's left, how it compares to usual, who spent it, and
/// this month's purchases.
struct CategoryDetailView: View {
    @Environment(BudgetStore.self) private var store
    let categoryId: String
    var month: Date? = nil
    /// A past month picked from the chart, opened as its own page.
    @State private var drill: MonthRef?
    @State private var adjusting = false

    var body: some View {
        let month = self.month ?? store.currentMonth
        let isCurrent = month == store.currentMonth
        let category = store.category(categoryId)
        let spent = store.spent(categoryId, in: month)
        let average = store.averageSpent(categoryId, before: month)
        let limit = category.flatMap { store.limit($0, in: month) } ?? 0
        let left = limit - spent
        let byOwner = store.spentByOwner(categoryId: categoryId, in: month)
        let transactions = store.data.transactions
            .filter { $0.categoryId == categoryId && store.isInMonth($0.date, month) }

        List {
            Section {
                VStack(alignment: .leading, spacing: 14) {
                    Text(limit == 0 ? Money.short(spent)
                         : left < 0 ? "\(Money.short(left)) over"
                         : Status(limit: limit, left: left).usedUp ? "Used up" : "\(Money.short(left)) left")
                        .heroNumber(44)
                        .foregroundStyle(limit == 0 ? Color.primary : Status(limit: limit, left: left).color)
                    if limit > 0 {
                        SplitBar(fraction: Double(spent) / Double(limit),
                                 segments: segments(byOwner),
                                 fill: Status(limit: limit, left: left).color,
                                 height: 10,
                                 marker: average.map { Double($0) / Double(limit) },
                                 markerLabel: average == nil ? nil : "usual",
                                 overflow: Theme.over)
                    }
                    // Four numbers side by side; two by two when the text is too big to fit.
                    let stats = statList(isCurrent: isCurrent, spent: spent, limit: limit, average: average, left: left)
                    ViewThatFits(in: .horizontal) {
                        Grid(alignment: .leading, horizontalSpacing: 16) {
                            GridRow { ForEach(stats, id: \.0) { stat($0.0, $0.1) } }
                        }
                        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                            ForEach(Array(stride(from: 0, to: stats.count, by: 2)), id: \.self) { i in
                                GridRow {
                                    stat(stats[i].0, stats[i].1)
                                    if i + 1 < stats.count { stat(stats[i + 1].0, stats[i + 1].1) }
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 6)
                // Change this one limit here; it has to fit what there is.
                if isCurrent, let category, store.everydayCategories.contains(where: { $0.id == category.id }) {
                    Button {
                        adjusting = true
                    } label: {
                        Label(limit > 0 ? "Adjust limit" : "Set a limit", systemImage: "slider.horizontal.3")
                            .fontWeight(.semibold)
                    }
                }
            }

            if let category { takeHomeSection(category, month: month, isCurrent: isCurrent) }

            if isCurrent {
                let days = store.calendar.range(of: .day, in: .month, for: month)?.count ?? 30
                let lastMonth = store.runningSpent(categoryId, in: store.month(-1, from: month))
                Section {
                    PaceChart(points: store.runningSpent(categoryId, in: month), target: limit,
                              daysInMonth: days, compare: lastMonth, height: 110)
                        .padding(.vertical, 6)
                } header: {
                    Text("This month so far")
                } footer: {
                    Text(limit > 0 ? "Dashed: an even pace to your \(Money.short(limit)) limit. Gray: last month."
                                   : "Gray: last month.")
                }
            }

            TrendSection(categoryId: categoryId, month: month,
                         limit: limit > 0 ? limit : nil, isCurrent: isCurrent) { picked in
                if picked != month { drill = MonthRef(date: picked) }
            }

            if !byOwner.isEmpty {
                Section("Who spent") {
                    ForEach(Owner.allCases.filter { (byOwner[$0] ?? 0) > 0 }) { owner in
                        HStack(spacing: 12) {
                            OwnerBadge(owner: owner, people: store.people, size: 32)
                            Text(store.people.name(owner))
                            Spacer()
                            Text(Money.short(byOwner[owner] ?? 0)).fontWeight(.semibold)
                        }
                    }
                }
            }

            Section(isCurrent ? "This month" : month.formatted(.dateTime.month(.wide).year())) {
                if transactions.isEmpty {
                    Text("Nothing yet").foregroundStyle(.secondary)
                }
                ForEach(transactions) { t in
                    TransactionRow(transaction: t, quickActions: true)
                }
            }
        }
        .navigationTitle(category?.name ?? "Category")
        .navigationBarTitleDisplayMode(.large)
        .navigationDestination(item: $drill) { CategoryDetailView(categoryId: categoryId, month: $0.date) }
        // On the page, not on a list section: sections are rebuilt as the
        // list updates, which closed the sheet the first time it opened.
        .sheet(isPresented: $adjusting) { LimitAdjustSheet(categoryId: categoryId) }
    }

    /// Its share of take-home pay (last month while this one is running),
    /// against its usual share, and whether it counts as a need or a want.
    @ViewBuilder
    private func takeHomeSection(_ category: Category, month: Date, isCurrent: Bool) -> some View {
        let shown = isCurrent ? store.month(-1, from: month) : month
        let share = shown >= store.firstFullMonth ? store.incomeShare(category.id, in: shown) : nil
        Section {
            if let share {
                LabeledContent("\(shown.formatted(.dateTime.month(.wide))) of take-home",
                               value: WhereItGoesSection.percent(share.now)
                                   + (share.usual.map { " · usually \(WhereItGoesSection.percent($0))" } ?? ""))
            }
            if category.group != "Bills" {
                Picker("Counts as", selection: Binding(get: { store.kind(of: category) },
                                                     set: { store.setKind($0, for: category.id) })) {
                    ForEach(BudgetStore.SpendKind.allCases, id: \.self) { Text($0.label).tag($0) }
                }
            }
        } footer: {
            if category.group != "Bills" {
                Text("Needs and wants are split in Trends, against the 50/30/20 guide.")
            }
        }
    }

    /// The numbers under the chart, as (label, value).
    private func statList(isCurrent: Bool, spent: Cents, limit: Cents, average: Cents?, left: Cents) -> [(String, String)] {
        var out: [(String, String)] = []
        out.append((isCurrent ? "This month" : "Spent", Money.short(spent)))
        if limit > 0 { out.append(("Limit", Money.short(limit))) }
        out.append(("Usual", average.map(Money.short) ?? "—"))
        let result: String
        if isCurrent { result = pace(spent: spent, limit: limit) }
        else if limit == 0 { result = "—" }
        else { result = left < 0 ? "Over" : "Under" }
        out.append((isCurrent ? "Pace" : "Result", result))
        return out
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.headline).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Compares spending so far with an even pace through the month.
    private func pace(spent: Cents, limit: Cents) -> String {
        guard limit > 0 else { return "—" }
        let cal = store.calendar
        let today = store.now()
        let days = Double(cal.range(of: .day, in: .month, for: today)!.count)
        let expected = Double(limit) * Double(cal.component(.day, from: today)) / days
        // Early in the month one normal purchase shouldn't read as "ahead".
        let allowance = max(expected * 1.1, Double(limit) * 0.25)
        if Double(spent) <= allowance { return "On track" }
        if spent > limit { return "Over" }
        return "Ahead"
    }
}

struct TransactionRow: View {
    @Environment(BudgetStore.self) private var store
    let transaction: Transaction
    /// Swipe or long-press to move it to another category or mark it business.
    var quickActions = false
    @State private var isEditing = false

    var body: some View {
        let account = store.account(transaction.accountId)
        Button { isEditing = true } label: {
            HStack(spacing: 12) {
                CategoryIcon(categoryId: transaction.tripId != nil ? "travel" : transaction.categoryId,
                             isTransfer: transaction.isTransfer,
                             isIncome: transaction.amount > 0 && !transaction.isTransfer,
                             owner: transaction.owner ?? account?.owner)
                AmountRow(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Merchant.clean(transaction.payee)).oneLine()
                        Text(detail(account))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .oneLine()
                    }
                } amount: {
                    Text(Money.signed(transaction.amount))
                        .font(.body.monospacedDigit())
                        .foregroundStyle(transaction.isTransfer ? Color.secondary
                                         : transaction.amount > 0 ? Theme.accent : Color.primary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $isEditing) { TransactionSheet(transactionId: transaction.id) }
        .modifier(QuickActions(on: quickActions && transaction.amount < 0 && !transaction.id.contains("#"),
                               transaction: transaction, edit: { isEditing = true }))
    }

    private func detail(_ account: Account?) -> String {
        // Who: the dot on the icon. The account only matters for transfers.
        var parts = [transaction.date.formatted(.dateTime.month(.abbreviated).day())]
        if transaction.isTransfer, let account { parts.append(account.institution) }
        if transaction.isBusiness {
            parts.append(transaction.amount > 0 ? "Business reimbursement" : "Business")
        } else if transaction.isTransfer {
            parts.append(store.transferLabel(transaction))
        } else if let trip = transaction.tripId.flatMap({ id in store.data.trips.first { $0.id == id } }) {
            parts.append(trip.name)
        } else if let splits = transaction.splits {
            parts.append("Split \(splits.count) ways")
        } else if transaction.id.contains("#"), let category = store.category(transaction.categoryId) {
            parts.append("\(category.name) · part of a split")
        } else if let category = store.category(transaction.categoryId) {
            parts.append(transaction.isHunch ? "\(category.name)?" : category.name)
        }
        if let note = transaction.note { parts.append(note) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Sorting new purchases

/// Purchases Upside sorted on a hunch. Confirm with ✓ or pick the right
/// category; either way it remembers the store.
struct ReviewView: View {
    @Environment(BudgetStore.self) private var store
    @State private var newCategoryFor: Transaction?
    @State private var prompt: BudgetStore.SortPrompt?
    @State private var newCategoryName = ""

    var body: some View {
        List {
            if !store.suggestedCategories.isEmpty {
                Section {
                    ForEach(store.suggestedCategories) { suggestion in
                        HStack(spacing: 12) {
                            Image(systemName: "sparkles")
                                .foregroundStyle(.white)
                                .frame(width: 30, height: 30)
                                .background(Color.purple, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("New category: \(suggestion.name)").font(.headline)
                                Text("\(suggestion.transactionIds.count) purchase\(suggestion.transactionIds.count == 1 ? "" : "s"), like \(Merchant.clean(suggestion.example))")
                                    .font(.footnote).foregroundStyle(.secondary).oneLine()
                            }
                            Spacer()
                            Button("Create") { withAnimation { store.accept(suggestion) } }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                        }
                    }
                } header: {
                    Text("Suggested")
                }
            }
            Section {
                ForEach(store.toCheck) { t in
                    CheckRow(transaction: t,
                             onConfirm: { withAnimation { store.confirm(t.id) } },
                             onPick: { id in withAnimation { prompt = store.sort(t.id, as: id) } },
                             onNew: { newCategoryName = ""; newCategoryFor = t })
                }
            } footer: {
                HStack(alignment: .firstTextBaseline) {
                    Text("Upside remembers each store.")
                    Spacer(minLength: 8)
                    LearnMore(topic: .sorting)
                }
            }
        }
        .overlay {
            if store.toCheck.isEmpty {
                ContentUnavailableView("All checked", systemImage: "checkmark.circle",
                                       description: Text("Upside is sure about every purchase."))
            }
        }
        .sortOthersPrompt($prompt)
        .navigationTitle("Check these")
        .alert("New category", isPresented: Binding(
            get: { newCategoryFor != nil },
            set: { if !$0 { newCategoryFor = nil } })) {
            TextField("Name", text: $newCategoryName)
            Button("Cancel", role: .cancel) { newCategoryFor = nil }
            Button("Create") {
                if let t = newCategoryFor, !newCategoryName.trimmingCharacters(in: .whitespaces).isEmpty {
                    let id = store.addCategory(newCategoryName, group: "Everyday")
                    withAnimation { prompt = store.sort(t.id, as: id) }
                }
                newCategoryFor = nil
            }
        } message: {
            if let t = newCategoryFor {
                Text("For \(Merchant.clean(t.payee)) and future purchases there.")
            }
        }
    }
}

// MARK: - Limits

struct LimitsView: View {
    @Environment(BudgetStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var showRecommended = LaunchArgs.open?.kind == "recommended"
    @State private var openLimit: String? = LaunchArgs.open?.kind == "limit" ? LaunchArgs.open?.id : nil

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { showRecommended = true } label: {
                        Label("Recommended categories", systemImage: "sparkles")
                    }
                } footer: {
                    Text("Tap a category to see how its limit was set.")
                }
                ForEach(store.groupedCategories) { group in
                    if group.name != "Trips" {
                        Section(group.name) {
                            ForEach(group.categories) { category in
                                LimitRow(category: category)
                                    .swipeActions {
                                        Button("Hide", role: .destructive) {
                                            withAnimation { store.hideCategory(category.id) }
                                        }
                                    }
                            }
                        }
                    }
                }
                AddCategorySection()
            }
            .navigationTitle("Categories")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showRecommended) { RecommendedCategoriesView() }
            .navigationDestination(isPresented: Binding(get: { openLimit != nil }, set: { if !$0 { openLimit = nil } })) {
                if let openLimit { LimitDetailView(categoryId: openLimit) }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

/// Add your own category.
private struct AddCategorySection: View {
    @Environment(BudgetStore.self) private var store
    @State private var name = ""
    @State private var group = "Everyday"

    var body: some View {
        Section {
            TextField("Category name", text: $name)
                .textInputAutocapitalization(.words)
            Picker("Group", selection: $group) {
                ForEach(store.groupNames.filter { $0 != "Trips" }, id: \.self) { Text($0).tag($0) }
            }
            Button("Add category") {
                withAnimation { store.addCategory(name, group: group) }
                name = ""
            }
            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
        } header: {
            Text("Add a category")
        } footer: {
            Text("Swipe left on a category to hide it. Its history stays.")
        }
    }
}

private struct LimitRow: View {
    @Environment(BudgetStore.self) private var store
    let category: Category

    var body: some View {
        NavigationLink {
            LimitDetailView(categoryId: category.id)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(category.name)
                    if let avg = store.averageSpent(category.id, before: store.currentMonth) {
                        Text("usual \(Money.short(avg))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Text(category.limit.map(Money.short) ?? "No limit")
                    .foregroundStyle(category.limit == nil ? .secondary : .primary)
                    .monospacedDigit()
            }
        }
    }
}

/// One category's limit: the last 3 months behind "usual", how the limit
/// was set, and where to change it.
struct LimitDetailView: View {
    @Environment(BudgetStore.self) private var store
    let categoryId: String

    var body: some View {
        if let category = store.category(categoryId) {
            let thisMonth = store.currentMonth
            let counted = store.averagingMonths(before: thisMonth)
            let shown = (1...3).map { store.month(-$0, from: thisMonth) }
            let usual = store.averageSpent(categoryId, before: thisMonth)
            let suggested = store.limitFromAverage(category)
            Form {
                Section {
                    ForEach(shown, id: \.self) { month in
                        LabeledContent(month.formatted(.dateTime.month(.wide))) {
                            if counted.contains(month) {
                                Text(Money.short(store.spent(categoryId, in: month))).monospacedDigit()
                            } else {
                                Text(month < store.firstFullMonth ? "not counted, partial month" : "no data")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    LabeledContent("Usual (average)") {
                        Text(usual.map(Money.short) ?? "—").fontWeight(.semibold).monospacedDigit()
                    }
                } header: {
                    Text("Last 3 months")
                } footer: {
                    if counted.count > 0 && counted.count < 3 {
                        Text("Averaged over \(counted.count) month\(counted.count == 1 ? "" : "s"); the others had no history yet.")
                    }
                }

                Section {
                    LabeledContent("Monthly limit") {
                        Text(category.limit.map(Money.short) ?? "No limit")
                            .font(.title3.weight(.semibold)).monospacedDigit()
                    }
                    let rolled = store.rolledIn(category, to: thisMonth)
                    if rolled > 0 {
                        LabeledContent("Rolled over from last month", value: "+" + Money.short(rolled))
                    }
                    if category.limit != nil {
                        Toggle("Roll over what’s left", isOn: Binding(
                            get: { category.rolloverSince != nil },
                            set: { on in withAnimation { store.setRollover(categoryId, on) } }))
                    }
                } header: {
                    Text("Limit")
                } footer: {
                    Text(explanation(category, usual: usual, suggested: suggested)
                         + (category.rolloverSince != nil ? " What's left rolls into next month." : ""))
                }

                if !category.isIncome && category.group != "Trips" {
                    Section {
                        Picker("Group", selection: Binding(get: { category.group },
                                                           set: { g in withAnimation { store.setGroup(categoryId, g) } })) {
                            Text("Everyday").tag("Everyday")
                            Text("Bills").tag("Bills")
                            Text("Minimize").tag(Category.avoidGroup)
                        }
                    } footer: {
                        Text("Minimize is for fees, fines and tickets: aim for $0.")
                    }
                }

                Section {
                    LabeledContent("Spent so far", value: Money.short(store.spent(categoryId, in: thisMonth)))
                    if let lowered = store.plan?.limits[categoryId] {
                        LabeledContent("This month only", value: Money.short(lowered))
                    }
                } header: {
                    Text(thisMonth.formatted(.dateTime.month(.wide)))
                }
            }
            .navigationTitle(category.name)
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    private func explanation(_ category: Category, usual: Cents?, suggested: Cents?) -> String {
        guard let limit = category.limit else {
            return suggested.map { "No limit yet. Your usual would round up to \(Money.short($0))." } ?? "No limit yet."
        }
        if let usual, let suggested, limit == suggested {
            return "Your usual \(Money.short(usual)), rounded up to the next $10."
        }
        if let suggested {
            return "You set this. Your usual \(Money.short(usual ?? 0)) would round up to \(Money.short(suggested))."
        }
        return "You set this. There isn't enough history for a usual yet."
    }
}

/// Six months of spending as bars, with the limit as a line and one
/// sentence on whether it's a trend or a one-off.
private struct TrendSection: View {
    @Environment(BudgetStore.self) private var store
    let categoryId: String
    let month: Date
    let limit: Cents?
    let isCurrent: Bool
    /// Opens a month's purchases in this category.
    let onPick: (Date) -> Void
    @State private var selected: Date?

    var body: some View {
        let points = store.monthlySpent(categoryId, endingAt: month)
        // The current month is still filling up, so it doesn't count toward the trend.
        let finished = isCurrent ? Array(points.dropLast()) : points
        if points.count >= 2 {
            Section {
                Chart {
                    ForEach(points) { point in
                        BarMark(x: .value("Month", point.month, unit: .month),
                                y: .value("Spent", Double(point.spent) / 100))
                            .foregroundStyle(point.month == month ? Theme.accent : Color.secondary.opacity(0.35))
                            .cornerRadius(4)
                    }
                    if let limit {
                        RuleMark(y: .value("Limit", Double(limit) / 100))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                            .foregroundStyle(.secondary)
                            .annotation(position: .top, alignment: .leading) {
                                Text("limit").font(.caption2).foregroundStyle(.secondary)
                            }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .month)) { _ in
                        AxisValueLabel(format: .dateTime.month(.narrow), centered: true)
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let dollars = value.as(Double.self) { Text(Money.short(Cents(dollars * 100))) }
                        }
                    }
                }
                .chartXSelection(value: $selected)
                .onChange(of: selected) { _, date in
                    guard let date else { return }
                    onPick(store.monthStart(date))
                    selected = nil
                }
                .frame(height: 150)
                .padding(.vertical, 6)
                .accessibilityLabel("Spending for the last \(points.count) months")
                .accessibilityValue(points.map { "\($0.month.formatted(.dateTime.month(.wide))) \(Money.short($0.spent))" }
                    .joined(separator: ", "))
                // The same months as rows: easier to tap, and VoiceOver can reach them.
                ForEach(points.reversed()) { point in
                    Button { onPick(point.month) } label: {
                        HStack {
                            Text(point.month.formatted(.dateTime.month(.wide).year()))
                                .foregroundStyle(.primary)
                            Spacer()
                            Text(Money.short(point.spent)).monospacedDigit().foregroundStyle(.secondary)
                            if point.month != month {
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(point.month == month)
                }
            } header: {
                Text("Last \(points.count) months")
            } footer: {
                Text([BudgetStore.trendNote(finished), "Tap a month to see its purchases."].compactMap { $0 }.joined(separator: " "))
            }
        }
    }
}

/// Categories Upside thinks would help, based on what you buy.
struct RecommendedCategoriesView: View {
    @Environment(BudgetStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let recommended = store.recommendedCategories()
        NavigationStack {
            List {
                if recommended.isEmpty {
                    ContentUnavailableView("Nothing to recommend", systemImage: "checkmark.circle",
                                           description: Text("Your spending fits the categories you have."))
                } else {
                    Section {
                        ForEach(recommended) { suggestion in
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(suggestion.name).font(.headline)
                                    Text("About \(Money.short(store.monthlyAverage(of: suggestion))) a month · \(suggestion.transactionIds.count) purchase\(suggestion.transactionIds.count == 1 ? "" : "s"), like \(Merchant.clean(suggestion.example))")
                                        .font(.footnote).foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                                Spacer()
                                Button("Add") { withAnimation { store.accept(suggestion) } }
                                    .buttonStyle(.bordered)
                                    .accessibilityLabel("Add \(suggestion.name)")
                            }
                        }
                    } footer: {
                        Text("New purchases from these stores follow.")
                    }
                }
            }
            .navigationTitle("Recommended categories")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

/// One purchase to check: the guessed category is shown as a button you
/// can tap to change, with a ✓ to agree.
private struct CheckRow: View {
    @Environment(BudgetStore.self) private var store
    let transaction: Transaction
    let onConfirm: () -> Void
    let onPick: (String) -> Void
    let onNew: () -> Void

    var body: some View {
        let t = transaction
        // No clue at all: ask instead of offering Shopping as a guess.
        let guess = t.isUnknown ? nil : store.category(t.categoryId)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(Merchant.clean(t.payee)).font(.headline).oneLine()
                Spacer()
                Text(Money.signed(t.amount)).font(.body.monospacedDigit())
            }
            Text([t.date.formatted(.dateTime.month(.abbreviated).day()), store.account(t.accountId)?.fullName]
                    .compactMap { $0 }.joined(separator: " · "))
                .font(.footnote).foregroundStyle(.secondary)
            HStack(spacing: 10) {
                categoryMenu(guess)
                Spacer()
                if guess != nil {
                    Button(action: onConfirm) {
                        Text("Right").font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityLabel("\(guess?.name ?? "") is right")
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func categoryMenu(_ guess: Category?) -> some View {
        Menu {
            Button { onPick(BankSync.transferCategory) } label: {
                Label("Card payment or transfer", systemImage: "arrow.left.arrow.right")
            }
            ForEach(store.groupedCategories) { group in
                Section(group.name) {
                    ForEach(group.categories) { c in Button(c.name) { onPick(c.id) } }
                }
            }
            Button(action: onNew) { Label("New category…", systemImage: "plus") }
        } label: {
            HStack(spacing: 4) {
                Text(guess.map { "\($0.name)?" } ?? "Choose a category")
                Image(systemName: "chevron.up.chevron.down").font(.caption2)
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(Theme.accent.opacity(0.14), in: Capsule())
            .foregroundStyle(Theme.accent)
        }
        .accessibilityLabel("Category: \(guess?.name ?? "none"). Tap to change")
    }
}

/// Swipe: Move… (the full editor) and Business. Long-press: move straight to
/// a category. One purchase only; the store learns nothing from it.
private struct QuickActions: ViewModifier {
    @Environment(BudgetStore.self) private var store
    let on: Bool
    let transaction: Transaction
    let edit: () -> Void

    func body(content: Content) -> some View {
        if on {
            content
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button {
                        Haptics.tap()
                        withAnimation { store.setBusiness(transaction.id, !transaction.isBusiness) }
                    } label: {
                        Label(transaction.isBusiness ? "Not business" : "Business", systemImage: "briefcase.fill")
                    }
                    .tint(.brown)
                    Button(action: edit) {
                        Label("Move", systemImage: "arrow.right.circle.fill")
                    }
                    .tint(.indigo)
                }
        } else {
            content
        }
    }
}
