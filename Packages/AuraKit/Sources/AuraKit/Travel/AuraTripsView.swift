// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import AuraStore
    import SwiftUI
    import Translation

    /// Trips (N12.15, docs/spec/rules.md#trips): where the person will be and when, so the travel
    /// card is ready before leaving. Now, Upcoming and Past.
    struct AuraTripsView: View {
        let model: AuraAppModel
        @State private var adding = false

        var body: some View {
            let lists = TripRules.lists(model.trips, today: model.today)
            List {
                Section {
                    Button("Add a Trip") { adding = true }
                        .accessibilityIdentifier("aura.trips.add")
                } footer: {
                    Text(
                        "The travel card is translated when you save a trip and kept on this device, so it opens without a signal. During the trip, Home and the emergency screen show the local emergency number."
                    )
                    .foregroundStyle(Color.primary)
                }
                section("Now", lists.now)
                section("Upcoming", lists.upcoming)
                section("Past", lists.past)
                if model.unreadableTrips > 0 {
                    Section {
                        Text(
                            "\(model.unreadableTrips) trips were saved by a newer version of AuraTrack7 and cannot be shown here. They are kept."
                        )
                        .accessibilityIdentifier("aura.trips.unreadable")
                    }
                }
            }
            .navigationTitle("Trips")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $adding) {
                NavigationStack { AuraTripForm(model: model, trip: nil) }
            }
        }

        @ViewBuilder
        private func section(_ title: LocalizedStringKey, _ trips: [Trip]) -> some View {
            if !trips.isEmpty {
                Section {
                    ForEach(trips) { trip in
                        NavigationLink {
                            AuraTripDetailView(model: model, tripId: trip.id)
                        } label: {
                            AuraTripRow(model: model, trip: trip)
                        }
                        .accessibilityIdentifier("aura.trips.trip.\(trip.country)")
                    }
                } header: {
                    AuraSectionHeader(title)
                }
            }
        }
    }

    /// The country, the days, and whether the card is ready.
    struct AuraTripRow: View {
        let model: AuraAppModel
        let trip: Trip

        var body: some View {
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: AuraAppModel.countryName(trip.country)).font(.headline)
                Text(verbatim: AuraTripText.days(trip))
                if model.travelCardParts.isEmpty {
                    Text("The emergency plan has no instructions yet.")
                } else if model.tripIsReady(trip) {
                    Label("Ready without a signal", systemImage: "checkmark.circle")
                } else if trip.translation != nil {
                    Label("The plan changed: Translate Again", systemImage: "arrow.clockwise")
                } else {
                    Label("Not prepared yet", systemImage: "exclamationmark.circle")
                }
            }
            .foregroundStyle(Color.primary)
            .accessibilityElement(children: .combine)
        }
    }

    enum AuraTripText {
        /// "3 Jul – 10 Jul 2027" in the app's language.
        static func days(_ trip: Trip) -> String {
            guard let first = LocalDates.parseDate(trip.firstDay, zone: .current),
                let last = LocalDates.parseDate(trip.lastDay, zone: .current)
            else { return "\(trip.firstDay) – \(trip.lastDay)" }
            let from = Date(timeIntervalSince1970: Double(first) / 1000)
            let to = Date(timeIntervalSince1970: Double(last) / 1000)
            return (from..<to.addingTimeInterval(1)).formatted(
                .interval.day().month(.abbreviated).year())
        }

        /// "10 July" in the app's language.
        static func day(_ text: String) -> String {
            guard let ms = LocalDates.parseDate(text, zone: .current) else { return text }
            return Date(timeIntervalSince1970: Double(ms) / 1000).formatted(
                .dateTime.day().month(.wide))
        }

        static func language(_ code: String) -> String {
            Locale.current.localizedString(forLanguageCode: code) ?? code
        }

        static func problem(_ problem: TripRules.Problem) -> String {
            switch problem {
            case .country: String(localized: "Choose a country.")
            case .firstDay, .lastDay: String(localized: "Choose the days again.")
            case .lastBeforeFirst: String(localized: "The last day is before the first.")
            case .tooLong: String(localized: "A trip is at most 365 days.")
            }
        }
    }

    // MARK: Preparing the card

    /// Translates the travel card for a trip on the device and keeps it with the trip
    /// (rules.md#trips 6). iOS asks to download the language when it is not there yet.
    struct AuraTripPreparer: ViewModifier {
        let model: AuraAppModel
        @Binding var tripId: String?
        @Binding var state: State

        enum State: Equatable { case idle, working, done, failed }

        @SwiftUI.State private var configuration: TranslationSession.Configuration?

        private var source: Locale.Language {
            Locale.Language(identifier: Bundle.main.preferredLocalizations.first ?? "en")
        }

        func body(content: Content) -> some View {
            content
                .onChange(of: state) { _, now in
                    if now == .working { start() }
                }
                .translationTask(configuration) { @concurrent [items = items] session in
                    let result = await Self.translations(of: items, with: session)
                    await MainActor.run { finish(result) }
                }
        }

        private var trip: Trip? { tripId.flatMap(model.trip) }

        private var items: [String: String] {
            var items = ["heading": String(localized: "Machine translation")]
            for part in model.travelCardParts {
                items["title.\(part.id)"] = part.title
                items[part.id] = part.text
            }
            return items
        }

        private func start() {
            guard let trip, !model.travelCardParts.isEmpty else {
                state = .failed
                return
            }
            let target = model.tripLanguage(trip)
            // The plan is already in the trip's language: kept as it is.
            if source.languageCode?.identifier == target {
                finish(items)
                return
            }
            let configuration = TranslationSession.Configuration(
                source: source, target: Locale.Language(identifier: target))
            if self.configuration == configuration {
                self.configuration?.invalidate()
            } else {
                self.configuration = configuration
            }
        }

        private func finish(_ result: [String: String]?) {
            guard let trip, let result else {
                state = .failed
                return
            }
            let parts = model.travelCardParts.map {
                TripTranslation.Part(
                    id: $0.id, title: $0.title, text: $0.text,
                    translatedTitle: result["title.\($0.id)"] ?? $0.title,
                    translatedText: result[$0.id] ?? $0.text)
            }
            let translation = TripTranslation(
                language: model.tripLanguage(trip), madeAtMs: model.currentMs,
                heading: result["heading"] ?? "", parts: parts)
            Task {
                state = await model.saveTripTranslation(trip.id, translation) ? .done : .failed
            }
        }

        private nonisolated static func translations(
            of items: [String: String], with session: TranslationSession
        ) async -> [String: String]? {
            let requests = items.map {
                TranslationSession.Request(sourceText: $0.value, clientIdentifier: $0.key)
            }
            do {
                var result: [String: String] = [:]
                for response in try await session.translations(from: requests) {
                    if let id = response.clientIdentifier { result[id] = response.targetText }
                }
                return result
            } catch {
                return nil
            }
        }
    }

    /// What preparing said, under the button.
    struct AuraPreparedNote: View {
        let state: AuraTripPreparer.State

        var body: some View {
            switch state {
            case .idle: EmptyView()
            case .working: ProgressView("Translating on this device…")
            case .done:
                Text("Ready: the travel card opens without a signal.")
                    .accessibilityIdentifier("aura.trip.ready")
            case .failed:
                Text(
                    "The card could not be translated now. With the internet, tap Translate Again before you leave."
                )
                .accessibilityIdentifier("aura.trip.failed")
            }
        }
    }

    // MARK: One trip

    struct AuraTripDetailView: View {
        let model: AuraAppModel
        let tripId: String
        @Environment(\.dismiss) private var dismiss
        @State private var preparing = AuraTripPreparer.State.idle
        @State private var preparedId: String?
        @State private var changing = false
        @State private var confirmingDelete = false

        var body: some View {
            Group {
                if let trip = model.trip(tripId) {
                    form(trip)
                } else {
                    Text("This trip was deleted.")
                }
            }
            .navigationTitle(model.trip(tripId).map { AuraAppModel.countryName($0.country) } ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .modifier(AuraTripPreparer(model: model, tripId: $preparedId, state: $preparing))
            .onAppear { preparedId = tripId }
        }

        private func form(_ trip: Trip) -> some View {
            Form {
                Section {
                    LabeledContent("Days") {
                        Text(verbatim: AuraTripText.days(trip)).foregroundStyle(Color.primary)
                    }
                    LabeledContent("Language") {
                        Text(verbatim: AuraTripText.language(model.tripLanguage(trip)))
                            .foregroundStyle(Color.primary)
                    }
                    let number = TripRules.number(country: trip.country)
                    LabeledContent("Emergency Number") {
                        Text(verbatim: number.number).foregroundStyle(Color.primary)
                    }
                    .accessibilityIdentifier("aura.trip.number")
                    Button("Change") { changing = true }
                        .accessibilityIdentifier("aura.trip.change")
                } footer: {
                    let number = TripRules.number(country: trip.country)
                    Group {
                        if !number.listed {
                            Text(
                                "This country is not in the app's list. 112 reaches emergency services from most mobile phones, but check the local number."
                            )
                        } else if number.also112 {
                            Text("112 also works.")
                        }
                    }
                    .foregroundStyle(Color.primary)
                }
                Section {
                    if model.travelCardParts.isEmpty {
                        Text(
                            "The emergency plan has no instructions yet. Add them in Settings > Emergency Plan."
                        )
                    } else {
                        if model.tripIsReady(trip), preparing != .done {
                            Text("Ready: the travel card opens without a signal.")
                        }
                        Button(
                            trip.translation == nil ? "Prepare the Travel Card" : "Translate Again"
                        ) {
                            preparing = .working
                        }
                        .disabled(preparing == .working)
                        .accessibilityIdentifier("aura.trip.prepare")
                        AuraPreparedNote(state: preparing)
                    }
                    NavigationLink("Open the Travel Card") {
                        AuraTravelCardView(model: model, trip: trip)
                    }
                    .accessibilityIdentifier("aura.trip.open")
                } header: {
                    AuraSectionHeader("Travel Card")
                } footer: {
                    Text(
                        "Translated on this device by Apple's translation. It is marked as a machine translation, with your own words underneath."
                    )
                    .foregroundStyle(Color.primary)
                }
                Section {
                    Button("Delete Trip", role: .destructive) { confirmingDelete = true }
                        .accessibilityIdentifier("aura.trip.delete")
                }
            }
            .sheet(isPresented: $changing) {
                NavigationStack { AuraTripForm(model: model, trip: trip) }
            }
            .confirmationDialog(
                "Delete this trip?", isPresented: $confirmingDelete, titleVisibility: .visible
            ) {
                Button("Delete Trip", role: .destructive) {
                    Task {
                        await model.deleteTrip(trip.id)
                        dismiss()
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Its travel card and reminder are deleted too. The emergency plan is kept.")
            }
        }
    }

    // MARK: Adding and changing

    struct AuraTripForm: View {
        let model: AuraAppModel
        let trip: Trip?
        @Environment(\.dismiss) private var dismiss
        @State private var country: String
        @State private var first: Date
        @State private var last: Date
        @State private var language: String
        @State private var languages: [String] = []
        @State private var problem: String?
        @State private var savedId: String?
        @State private var preparing = AuraTripPreparer.State.idle

        init(model: AuraAppModel, trip: Trip?) {
            self.model = model
            self.trip = trip
            let now = Date.now
            func date(_ day: String?) -> Date? {
                day.flatMap { LocalDates.parseDate($0, zone: .current) }
                    .map { Date(timeIntervalSince1970: Double($0) / 1000) }
            }
            _country = State(initialValue: trip?.country ?? "")
            _first = State(initialValue: date(trip?.firstDay) ?? now)
            _last = State(initialValue: date(trip?.lastDay) ?? now.addingTimeInterval(7 * 86_400))
            _language = State(initialValue: trip.map(model.tripLanguage) ?? "")
        }

        var body: some View {
            Form {
                if savedId == nil {
                    fields
                } else {
                    Section {
                        Text("The trip is saved.")
                        AuraPreparedNote(state: preparing)
                        if preparing == .failed {
                            Button("Translate Again") { preparing = .working }
                                .accessibilityIdentifier("aura.tripForm.retry")
                        }
                    }
                }
            }
            .navigationTitle(trip == nil ? "Add a Trip" : "Change the Trip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if savedId == nil {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { dismiss() }
                            .keyboardShortcut(.cancelAction)
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { Task { await save() } }
                            .accessibilityIdentifier("aura.tripForm.save")
                            .keyboardShortcut(.defaultAction)
                    }
                } else {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                            .disabled(preparing == .working)
                            .accessibilityIdentifier("aura.tripForm.done")
                            .keyboardShortcut(.defaultAction)
                    }
                }
            }
            .modifier(AuraTripPreparer(model: model, tripId: $savedId, state: $preparing))
            .interactiveDismissDisabled(preparing == .working)
            .task { await loadLanguages() }
            .onChange(of: country) { _, code in
                language = AuraAppModel.mainLanguage(of: code)
            }
        }

        @ViewBuilder private var fields: some View {
            Section {
                Picker("Country", selection: $country) {
                    Text("Choose").tag("")
                    ForEach(Self.countries, id: \.self) { code in
                        Text(verbatim: AuraAppModel.countryName(code)).tag(code)
                    }
                }
                .pickerStyle(.navigationLink)
                .accessibilityIdentifier("aura.tripForm.country")
                DatePicker("First Day", selection: $first, displayedComponents: .date)
                    .accessibilityIdentifier("aura.tripForm.first")
                DatePicker("Last Day", selection: $last, displayedComponents: .date)
                    .accessibilityIdentifier("aura.tripForm.last")
            } footer: {
                if let problem {
                    Text(verbatim: problem).foregroundStyle(Color.primary)
                        .accessibilityIdentifier("aura.tripForm.problem")
                }
            }
            Section {
                Picker("Language", selection: $language) {
                    ForEach(languageChoices, id: \.self) { code in
                        Text(verbatim: AuraTripText.language(code)).tag(code)
                    }
                }
                .pickerStyle(.navigationLink)
                .accessibilityIdentifier("aura.tripForm.language")
            } footer: {
                Text(
                    "The language the travel card is translated into: the country's main language, unless you choose another. This device may need to download it."
                )
                .foregroundStyle(Color.primary)
            }
        }

        /// Every country the iPhone knows, by name.
        private static let countries: [String] = Locale.Region.isoRegions
            .map(\.identifier)
            .filter { $0.count == 2 && $0.allSatisfy { ("A"..."Z").contains($0) } }
            .sorted {
                AuraAppModel.countryName($0).localizedStandardCompare(
                    AuraAppModel.countryName($1)) == .orderedAscending
            }

        /// The languages the iPhone can translate into, with the chosen one always there.
        private var languageChoices: [String] {
            var codes = languages
            if !language.isEmpty, !codes.contains(language) { codes.insert(language, at: 0) }
            return codes
        }

        private func loadLanguages() async {
            let supported = await Self.supportedLanguages()
            languages = Array(Set(supported.compactMap { $0.languageCode?.identifier }))
                .sorted {
                    AuraTripText.language($0).localizedStandardCompare(AuraTripText.language($1))
                        == .orderedAscending
                }
        }

        /// The languages this device can translate into (downloaded on first use).
        private nonisolated static func supportedLanguages() async -> [Locale.Language] {
            await LanguageAvailability().supportedLanguages
        }

        private func save() async {
            let firstDay = LocalDates.dateKey(
                ms: Int64(first.timeIntervalSince1970 * 1000), zone: .current)
            let lastDay = LocalDates.dateKey(
                ms: Int64(last.timeIntervalSince1970 * 1000), zone: .current)
            do {
                if let trip {
                    try await model.changeTrip(
                        trip, country: country, firstDay: firstDay, lastDay: lastDay,
                        language: language)
                    savedId = trip.id
                } else {
                    savedId = try await model.addTrip(
                        country: country, firstDay: firstDay, lastDay: lastDay, language: language
                    ).id
                }
            } catch TripError.notAllowed(let reason) {
                problem = AuraTripText.problem(reason)
                return
            } catch {
                problem = String(localized: "The trip could not be saved. Nothing was changed.")
                return
            }
            problem = nil
            // Prepared now, while there is internet (rules.md#trips 6).
            if model.travelCardParts.isEmpty {
                preparing = .idle
            } else if let saved = savedId.flatMap(model.trip), model.tripIsReady(saved) {
                preparing = .done
            } else {
                preparing = .working
            }
        }
    }

    // MARK: Home during a trip

    /// Home during a trip (rules.md#trips 8): the country, until when, the local number and the
    /// travel card.
    struct AuraTripHomeCard: View {
        let model: AuraAppModel
        let trip: Trip
        @State private var showingCard = false

        var body: some View {
            let number = TripRules.number(country: trip.country).number
            VStack(alignment: .leading, spacing: 10) {
                Label {
                    Text(
                        "Travelling: \(AuraAppModel.countryName(trip.country)) until \(AuraTripText.day(trip.lastDay))"
                    )
                    .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "airplane")
                }
                .font(.headline)
                let digits = number.filter { $0.isNumber || $0 == "+" }
                if let url = URL(string: "tel:\(digits)") {
                    Link(destination: url) {
                        // On one line when it fits; otherwise the number on its own line under
                        // the words, never cut short.
                        HStack(spacing: 8) {
                            Image(systemName: "phone").accessibilityHidden(true)
                            ViewThatFits(in: .horizontal) {
                                Text("Emergency Number: \(number)").fixedSize()
                                VStack(spacing: 2) {
                                    Text("Emergency Number")
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text(verbatim: number).fixedSize()
                                }
                                .multilineTextAlignment(.center)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .accessibilityIdentifier("aura.home.tripCall")
                }
                Button("Travel Card", systemImage: "globe") { showingCard = true }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .accessibilityIdentifier("aura.home.tripCard")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // A container, so the buttons keep their own identifiers.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("aura.home.trip")
            .sheet(isPresented: $showingCard) {
                NavigationStack {
                    // Not pinned to the trip: the location, when allowed, wins (rules.md#trips 5).
                    AuraTravelCardView(model: model)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { showingCard = false }
                                    .keyboardShortcut(.defaultAction)
                            }
                        }
                }
            }
        }
    }
#endif
