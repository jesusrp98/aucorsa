import AucorsaKit
import SwiftUI

enum BonobusRoute: Hashable { case card, movements }

/// Colors from the Flutter app's dark rainbow scheme, seeded with AUCORSA green.
private extension Color {
    static let bonobusPrimary = Color(.sRGB, red: 148/255, green: 215/255, blue: 133/255)
    static let bonobusContainer = Color(.sRGB, red: 18/255, green: 82/255, blue: 16/255)
    static let bonobusOnContainer = Color(.sRGB, red: 175/255, green: 244/255, blue: 159/255)
    /// The amber that flags a pending top-up, from an amber-seeded dark scheme.
    static let bonobusPending = Color(.sRGB, red: 233/255, green: 193/255, blue: 108/255)
}

/// A short label such as `Jul 6, 6:33 PM`, dropping the year when it is this
/// one, like `DateTimeExtension.shortDateTimeLabel` on the phone.
private func shortDateTimeLabel(_ date: Date, now: Date = .now) -> String {
    var day = Date.FormatStyle.dateTime.month(.abbreviated).day()
    if !Calendar.current.isDate(date, equalTo: now, toGranularity: .year) { day = day.year() }
    return "\(date.formatted(day)), \(date.formatted(.dateTime.hour().minute()))"
}

private extension VerticalAlignment {
    /// The middle of the balance pill, which stays in the middle of the screen.
    enum BalanceCenter: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context[VerticalAlignment.center] }
    }
    static let balanceCenter = VerticalAlignment(BalanceCenter.self)
}

/// The bonobus page of the phone app: the balance, with the movement history
/// one tap away in the top-trailing corner.
struct BonobusPage: View {
    @EnvironmentObject private var preferences: WatchPreferences
    @State private var loading = false
    @State private var failed = false

    var body: some View {
        if let card = preferences.bonobus {
            VStack(spacing: 6) {
                BalancePill(balance: card.balance, loading: loading)
                    .alignmentGuide(.balanceCenter) { $0[VerticalAlignment.center] }
                if failed {
                    Button { Task { await refresh() } } label: {
                        (Text("AUCORSA data could not be loaded").foregroundStyle(.secondary)
                         + Text(verbatim: " ")
                         + Text("Retry").foregroundStyle(Color.bonobusPrimary))
                            .font(.footnote)
                            .multilineTextAlignment(.center)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("bonobus-retry")
                }
            }
            // A failed refresh hangs below the balance without moving it off centre.
            .frame(maxWidth: .infinity, maxHeight: .infinity,
                   alignment: Alignment(horizontal: .center, vertical: .balanceCenter))
            .overlay(alignment: .bottom) {
                if let date = card.lastUpdatedDate {
                    Text("Last updated \(shortDateTimeLabel(date))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        // Leaves the same gap below the text as the clock leaves above itself.
                        .padding(.bottom, 16)
                }
            }
            // Centre the balance on the whole screen, not just below the title.
            .ignoresSafeArea()
            .toolbar {
                if card.provider == .aucorsa {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink(value: BonobusRoute.movements) {
                            Label("Movement history", systemImage: "list.bullet.rectangle.portrait")
                        }
                        .accessibilityIdentifier("bonobus-movements")
                    }
                }
            }
            .task(id: card.id) {
                // Opening the page again straight away should not ask AUCORSA every time.
                guard (card.lastUpdatedDate ?? .distantPast).timeIntervalSinceNow < -60 else { return }
                await refresh()
            }
        } else {
            ContentUnavailableView {
                Label("Bonobus", systemImage: "creditcard")
            } description: {
                Text("Add your bonobus in Aucorsa GO! on your iPhone to see it here.")
            }
        }
    }

    /// Consorcio cards keep their balance on the card itself, which only the
    /// phone can read over NFC; AUCORSA answers for a card number alone.
    private func refresh() async {
        guard let card = preferences.bonobus, card.provider == .aucorsa, !loading else { return }
        loading = true
        failed = false
        defer { loading = false }
        do {
            let fetched = try await fetch(card.id)
            preferences.updateBonobus(id: card.id, card: fetched)
        } catch {
            if !Task.isCancelled { failed = true }
        }
    }

    private func fetch(_ id: String) async throws -> BonobusCard {
        #if targetEnvironment(simulator)
        if let fixture = ProcessInfo.processInfo.environment["UITEST_BONOBUS_REFRESH"] {
            try await Task.sleep(for: .seconds(2))
            let parts = fixture.split(separator: "|").map(String.init)
            guard parts.count == 2 else { throw AucorsaError.unexpectedResponse }
            return BonobusCard(title: parts[0], balance: parts[1])
        }
        #endif
        return try await AucorsaClient.shared.bonobusCard(number: id)
    }
}

private struct BalancePill: View {
    let balance: String?
    let loading: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isLuminanceReduced) private var dimmed
    @ScaledMetric(relativeTo: .largeTitle) private var fontSize: CGFloat = 46

    var body: some View {
        Text(verbatim: balance ?? "—")
            .font(.system(size: fontSize, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .foregroundStyle(Color.bonobusOnContainer)
            .padding(.horizontal, 26)
            .padding(.vertical, 16)
            .frame(minWidth: 150)
            .background(Color.bonobusContainer, in: Capsule())
            .overlay {
                if loading && !reduceMotion && !dimmed {
                    // The same sweep the phone lays over the balance while it loads.
                    GeometryReader { geometry in
                        TimelineView(.animation(minimumInterval: 1.0 / 24)) { context in
                            let phase = context.date.timeIntervalSinceReferenceDate
                                .truncatingRemainder(dividingBy: 1.5) / 1.5
                            LinearGradient(colors: [.clear, .white.opacity(0.3), .clear],
                                           startPoint: .leading, endPoint: .trailing)
                                .offset(x: geometry.size.width * (2 * phase - 1))
                        }
                    }
                    .clipShape(Capsule())
                    .allowsHitTesting(false)
                }
            }
            .accessibilityLabel(balance.map { Text(verbatim: $0) } ?? Text("Loading"))
            .accessibilityIdentifier("bonobus-balance-value")
    }
}

/// The movement history the phone last downloaded, grouped like the phone's.
struct BonobusMovementsPage: View {
    @EnvironmentObject private var preferences: WatchPreferences

    var body: some View {
        Group {
            if let movements = preferences.bonobus?.movements {
                if movements.isEmpty {
                    ContentUnavailableView {
                        Label("No movements", systemImage: "list.bullet.rectangle.portrait")
                    } description: {
                        Text("AUCORSA did not return any movements for this bonobus.")
                    }
                } else {
                    List {
                        ForEach(Array(Self.sections(movements).enumerated()), id: \.offset) { _, section in
                            Section {
                                ForEach(Array(section.movements.enumerated()), id: \.offset) { _, movement in
                                    MovementRow(movement: movement)
                                }
                            } header: {
                                Text(section.title)
                            }
                        }
                    }
                }
            } else {
                ContentUnavailableView {
                    Label("Movement history", systemImage: "list.bullet.rectangle.portrait")
                } description: {
                    Text("Open Movement history in Aucorsa GO! on your iPhone to sync it.")
                }
            }
        }
        .navigationTitle("Movements")
    }

    /// Port of `_groupMovements`: today, yesterday, this week, this month,
    /// then each month of this year and each earlier year.
    static func sections(_ movements: [BonobusMovement], now: Date = .now,
                         calendar: Calendar = .current) -> [(title: String, movements: [BonobusMovement])] {
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)!
        // Weeks start on Monday on the phone, whatever the locale says.
        let weekday = (calendar.component(.weekday, from: today) + 5) % 7
        let weekStart = calendar.date(byAdding: .day, value: -weekday, to: today)!

        func title(for movement: BonobusMovement) -> String {
            guard let day = movement.day(in: calendar) else { return String(localized: "Other movements") }
            if day == today { return String(localized: "Today") }
            if day == yesterday { return String(localized: "Yesterday") }
            if day >= weekStart && day < today { return String(localized: "This week") }
            if calendar.isDate(day, equalTo: today, toGranularity: .month) { return String(localized: "This month") }
            if calendar.isDate(day, equalTo: today, toGranularity: .year) {
                return day.formatted(.dateTime.month(.wide))
            }
            return String(calendar.component(.year, from: day))
        }

        var sections: [(title: String, movements: [BonobusMovement])] = []
        for movement in movements {
            let title = title(for: movement)
            if let index = sections.firstIndex(where: { $0.title == title }) {
                sections[index].movements.append(movement)
            } else {
                sections.append((title, [movement]))
            }
        }
        return sections
    }
}

private struct MovementRow: View {
    let movement: BonobusMovement

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.body)
                .foregroundStyle(.secondary)
                .frame(width: 22)
                .accessibilityHidden(true)
            // The date leads the row and the amount sits under it; the icon
            // tells the kind of movement apart.
            VStack(alignment: .leading, spacing: 2) {
                FadingTextLine(text: Text(verbatim: dateLabel)).font(.body)
                Text(verbatim: movement.signedAmount)
                    .font(.body.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(amountColor)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // VoiceOver still names the kind of movement the icon shows.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title + Text(verbatim: ", \(dateLabel), \(movement.signedAmount)"))
        .accessibilityIdentifier("movement-row")
    }

    private var title: Text {
        if movement.isPending { return Text("Pending online top-up") }
        switch movement.kind {
        case .topUp: return Text("Online top-up")
        case .transfer: return Text("Transfer")
        case .journey: return Text("Bus journey")
        case .other: return Text(verbatim: movement.operation)
        }
    }

    private var symbol: String {
        switch movement.kind {
        case .topUp: "creditcard.fill"
        case .transfer: "arrow.triangle.branch"
        case .journey: "wave.3.right"
        case .other: "bus.fill"
        }
    }

    private var amountColor: Color {
        if movement.isPending { return .bonobusPending }
        // Money in stands out; journeys and transfers stay quieter.
        return movement.kind == .topUp ? .bonobusPrimary : .secondary
    }

    private var dateLabel: String {
        movement.moment().map { shortDateTimeLabel($0) } ?? "\(movement.date) · \(movement.time)"
    }
}
