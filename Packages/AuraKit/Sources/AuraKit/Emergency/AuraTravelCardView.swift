// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import SwiftUI
    import Translation

    /// The travel card (N12.14): the plan's "what to do", rescue medication and "when to call",
    /// translated on this iPhone into the language of the country you are in, with the original
    /// below and the local emergency number. Shown large, for handing the phone to someone.
    ///
    /// The translation is Apple's Translation framework, on the device: iOS asks once to download
    /// the language, and the text does not leave the phone. The country comes from the location
    /// when allowed (asked when the card opens; Apple Maps names the country), otherwise from the
    /// picker, starting at the phone's region.
    struct AuraTravelCardView: View {
        let model: AuraAppModel
        /// Opened for this trip (N12.15): its country and its kept translation, no location.
        /// Without one, the location when allowed, else the current trip, else the region.
        let trip: Trip?
        /// Chooses the country's language and the location on opening. Off for the audit's
        /// screen, which checks this card and not the system's language download prompt.
        let choosesForYou: Bool

        @State private var location = AuraLocation()
        @State private var region: String
        @State private var regionFromLocation = false
        @State private var finding = false
        @State private var languages: [Locale.Language] = []
        @State private var target: Locale.Language?
        @State private var configuration: TranslationSession.Configuration?
        @State private var translated: [String: String] = [:]
        @State private var translationFailed = false

        init(model: AuraAppModel, trip: Trip? = nil, choosesForYou: Bool = true) {
            self.model = model
            self.trip = trip
            self.choosesForYou = choosesForYou
            _region = State(
                initialValue: trip?.country ?? model.currentTrip?.country
                    ?? Locale.current.region?.identifier ?? "NO")
        }

        /// One part of the card: an id, the heading and the family's text.
        private struct Part: Identifiable {
            let id: String
            let title: String
            let text: String
        }

        private var parts: [Part] {
            model.travelCardParts.map { Part(id: $0.id, title: $0.title, text: $0.text) }
        }

        /// The trip whose kept card applies: the one opened for, else the current one, when the
        /// card shows its country.
        private var keptTrip: Trip? {
            let candidate = trip ?? model.currentTrip
            guard let candidate, candidate.country == region else { return nil }
            return candidate
        }

        /// The kept translation, when it is current and in the chosen language (rules.md#trips 6).
        private var kept: TripTranslation? {
            guard let keptTrip, let target, model.tripIsReady(keptTrip),
                target.languageCode?.identifier == model.tripLanguage(keptTrip)
            else { return nil }
            return keptTrip.translation
        }

        /// The language the plan was typed in: taken to be the app's language.
        private var source: Locale.Language {
            Locale.Language(identifier: Bundle.main.preferredLocalizations.first ?? "en")
        }

        private var sameLanguage: Bool {
            guard let target else { return false }
            return target.languageCode == source.languageCode
        }

        private var localNumber: String { EmergencyPlanContent.number(region: region) }
        private var listed: Bool { EmergencyPlanContent.numbers[region] != nil }

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    choices
                    callLocal
                    if parts.isEmpty {
                        Text(
                            "The emergency plan has no instructions yet. Add them in Settings > Emergency Plan."
                        )
                        .accessibilityIdentifier("aura.travel.empty")
                    } else {
                        card
                    }
                }
                .padding()
            }
            .navigationTitle("Travel Card")
            .navigationBarTitleDisplayMode(.inline)
            .task { await start() }
            .onChange(of: region) { _, _ in chooseLanguage() }
            .onChange(of: target) { _, _ in translate() }
            .translationTask(configuration) { @concurrent [items = translationItems] session in
                // The session is used off the main actor; only the answers come back to it.
                let result = await Self.translations(of: items, with: session)
                await MainActor.run {
                    translated = result ?? [:]
                    translationFailed = result == nil
                }
            }
        }

        /// What the card translates: each part's heading and text, and the "Machine translation"
        /// heading, keyed so the answers can be matched.
        private var translationItems: [String: String] {
            var items = ["heading": String(localized: "Machine translation")]
            for part in parts {
                items["title.\(part.id)"] = part.title
                items[part.id] = part.text
            }
            return items
        }

        /// Translates on the device, away from the main actor; nil when it could not.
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

        // MARK: Where and which language

        private var choices: some View {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Country", selection: $region) {
                    ForEach(regions, id: \.self) { code in
                        Text(verbatim: Locale.current.localizedString(forRegionCode: code) ?? code)
                            .tag(code)
                    }
                }
                .pickerStyle(.navigationLink)
                // The text colour, not the tint: on the page the tint is below 4.5:1.
                .tint(.primary)
                .accessibilityIdentifier("aura.travel.country")
                if finding {
                    ProgressView("Finding the country…")
                } else if regionFromLocation {
                    Text("Found from your location.").font(.footnote)
                } else if location.state == false {
                    Text(
                        "AuraTrack7 is not allowed to use your location. Choose the country yourself."
                    )
                    .font(.footnote)
                }
                if !languages.isEmpty {
                    Picker("Language", selection: $target) {
                        Text("Choose").tag(Locale.Language?.none)
                        ForEach(languages, id: \.maximalIdentifier) { language in
                            Text(verbatim: name(of: language)).tag(Optional(language))
                        }
                    }
                    .pickerStyle(.navigationLink)
                    // The text colour, not the tint: on the page the tint is below 4.5:1.
                    .tint(.primary)
                    .accessibilityIdentifier("aura.travel.language")
                }
            }
        }

        /// The countries in the bundled list, plus the one the phone is in.
        private var regions: [String] {
            var codes = Set(EmergencyPlanContent.numbers.keys)
            codes.insert(region)
            return codes.sorted {
                (Locale.current.localizedString(forRegionCode: $0) ?? $0)
                    .localizedStandardCompare(
                        Locale.current.localizedString(forRegionCode: $1) ?? $1)
                    == .orderedAscending
            }
        }

        private func name(of language: Locale.Language) -> String {
            Locale.current.localizedString(forIdentifier: language.minimalIdentifier)
                ?? language.minimalIdentifier
        }

        // MARK: The card

        private var callLocal: some View {
            VStack(alignment: .leading, spacing: 6) {
                let digits = localNumber.filter { $0.isNumber || $0 == "+" }
                if let url = URL(string: "tel:\(digits)") {
                    Link(destination: url) {
                        Label {
                            Text("Call \(localNumber)")
                        } icon: {
                            Image(systemName: "phone.fill")
                        }
                        .font(.title2.bold())
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.auraDanger)
                    .controlSize(.large)
                    .accessibilityIdentifier("aura.travel.call")
                }
                if !listed {
                    Text(
                        "This country is not in the app's list. 112 reaches emergency services from most mobile phones, but check the local number."
                    )
                    .font(.footnote)
                }
            }
        }

        private var card: some View {
            VStack(alignment: .leading, spacing: 20) {
                if target != nil, !sameLanguage {
                    VStack(alignment: .leading, spacing: 2) {
                        if let heading = translated["heading"] {
                            Text(verbatim: heading).font(.headline)
                        }
                        Text("Machine translation").font(.headline)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("aura.travel.machineTranslation")
                    if let kept {
                        Text(
                            "Prepared on \(Date(timeIntervalSince1970: Double(kept.madeAtMs) / 1000).formatted(date: .abbreviated, time: .omitted)). Opens without a signal."
                        )
                        .font(.footnote)
                        .accessibilityIdentifier("aura.travel.prepared")
                    } else if translationFailed {
                        Text("The translation is not available. The original is shown.")
                    } else if translated.isEmpty {
                        ProgressView("Translating on this device…")
                    }
                }
                ForEach(parts) { part in
                    VStack(alignment: .leading, spacing: 8) {
                        if let title = translated["title.\(part.id)"],
                            let text = translated[part.id],
                            !sameLanguage
                        {
                            Text(verbatim: title).font(.title2.bold())
                                .accessibilityAddTraits(.isHeader)
                            Text(verbatim: text).font(.title3)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("Original").font(.subheadline.bold()).padding(.top, 4)
                            Text(verbatim: part.title).bold()
                            Text(verbatim: part.text).fixedSize(horizontal: false, vertical: true)
                        } else {
                            Text(verbatim: part.title).font(.title2.bold())
                                .accessibilityAddTraits(.isHeader)
                            Text(verbatim: part.text).font(.title3)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary, in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("aura.travel.part.\(part.id)")
                }
            }
        }

        // MARK: Steps

        private func start() async {
            languages = await Self.supportedLanguages()
                .filter { $0.languageCode != source.languageCode }
                .sorted { name(of: $0).localizedStandardCompare(name(of: $1)) == .orderedAscending }
            guard choosesForYou else { return }
            chooseLanguage()
            // A card opened for a trip stays on the trip's country.
            guard trip == nil, location.state != false else { return }
            finding = true
            if let found = await location.currentRegion() {
                region = found.uppercased()
                regionFromLocation = true
            }
            finding = false
        }

        /// The languages this device can translate into (downloaded on first use).
        private nonisolated static func supportedLanguages() async -> [Locale.Language] {
            await LanguageAvailability().supportedLanguages
        }

        /// The country's main language, when the device can translate into it.
        private func chooseLanguage() {
            if let keptTrip {
                let code = model.tripLanguage(keptTrip)
                if let language = languages.first(where: { $0.languageCode?.identifier == code }) {
                    target = language
                    return
                }
            }
            let likely = Locale.Language(identifier: "und-\(region)").maximalIdentifier
            let code = Locale.Language(identifier: likely).languageCode
            target = languages.first { $0.languageCode == code } ?? target
        }

        private func translate() {
            translated = [:]
            translationFailed = false
            guard let target, !sameLanguage, !parts.isEmpty else {
                configuration = nil
                return
            }
            // Prepared before leaving: no signal needed.
            if let kept {
                var result = ["heading": kept.heading]
                for part in kept.parts {
                    result["title.\(part.id)"] = part.translatedTitle
                    result[part.id] = part.translatedText
                }
                translated = result
                configuration = nil
                return
            }
            configuration = TranslationSession.Configuration(source: source, target: target)
        }
    }
#endif
