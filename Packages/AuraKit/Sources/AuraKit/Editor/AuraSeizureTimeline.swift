// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraRules
    import SwiftUI

    /// What the vertical timeline shows (F-314), worked out from a seizure or a draft.
    struct AuraTimelineData: Equatable {
        struct Symptom: Equatable, Identifiable {
            let id: String
            let text: String
            let area: String?
            let isFirst: Bool
        }

        /// Symptoms that happened together share one leader line.
        struct Moment: Equatable, Identifiable {
            let id: String
            /// "~0:10 later", "0:04 later", "Same time" or nil when not known.
            let gap: String?
            let symptoms: [Symptom]
        }

        struct Band: Equatable, Identifiable {
            var id: String { phase }
            /// The phase code; a phase this version does not know keeps its code.
            let phase: String
            let lines: [String]
            let moments: [Moment]
        }

        let bands: [Band]

        init(
            phases: SeizurePhases, entries: [SymptomEntry], visible: [SymptomPhase],
            prodromeSec: Int?, stoppedByTimer: Bool, notBackYet: Bool, custom: [CustomCode]
        ) {
            let lengths = SeizureLengths(phases)
            func hms(_ sec: Int?) -> String? { sec.map { DurationDigits.text(seconds: $0) } }
            func lines(_ phase: SymptomPhase) -> [String] {
                switch phase {
                case .prodrome:
                    return prodromeSec.flatMap { $0 > 0 ? $0 : nil }.map {
                        [
                            String(
                                localized:
                                    "About \(DurationDigits.text(seconds: $0)) Before the Start")
                        ]
                    } ?? []
                case .aura:
                    var out = [
                        String(
                            localized:
                                "Start \(Date(timeIntervalSince1970: Double(phases.startMs) / 1000).formatted(date: .abbreviated, time: .standard))"
                        )
                    ]
                    if let aura = hms(lengths.auraSec) {
                        out.append(String(localized: "Aura \(aura)"))
                    }
                    return out
                case .seizure:
                    if stoppedByTimer {
                        return [
                            String(
                                localized:
                                    "The Timer Stopped Itself at 12 Minutes; the End Is Unknown")
                        ]
                    }
                    return hms(lengths.seizureLengthSec).map {
                        [String(localized: "Seizure Length \($0), Aura Included")]
                    } ?? []
                case .recovery:
                    if notBackYet { return [String(localized: "Not Back to Usual Self Yet")] }
                    return hms(
                        SeizureEditing.recoverySeconds(
                            seizureEndMs: phases.seizureEndMs, recoveryEndMs: phases.recoveryEndMs)
                    ).map { [String(localized: "Recovery \($0)")] } ?? []
                }
            }
            func moments(_ phase: String) -> [Moment] {
                let inPhase = entries.filter { $0.phase == phase }.sorted { $0.order < $1.order }
                var out: [Moment] = []
                for entry in inPhase {
                    let symptom = Symptom(
                        id: entry.id, text: AuraLabels.text(entry.code, custom: custom),
                        area: AuraLabels.places(entry.places, direction: entry.direction),
                        isFirst: entry.isFirst)
                    if let last = out.last, last.id == "m\(entry.moment)" {
                        out[out.count - 1] = Moment(
                            id: last.id, gap: last.gap, symptoms: last.symptoms + [symptom])
                    } else {
                        out.append(
                            Moment(
                                id: "m\(entry.moment)",
                                gap: phase == "prodrome" || entry.isFirst
                                    ? nil : Self.gapText(entry.sincePrevious),
                                symptoms: [symptom]))
                    }
                }
                return out
            }
            var bands = visible.map {
                Band(phase: $0.rawValue, lines: lines($0), moments: moments($0.rawValue))
            }
            // Symptoms in a phase this version does not know are shown, never dropped (D-18).
            let known = Set(SymptomPhase.allCases.map(\.rawValue))
            for phase in Set(entries.map(\.phase)).subtracting(known).sorted() {
                bands.append(Band(phase: phase, lines: [], moments: moments(phase)))
            }
            // A band hidden for an aura-like seizure still shows when symptoms are in it.
            for phase in SymptomPhase.allCases
            where !visible.contains(phase)
                && entries.contains(where: { $0.phase == phase.rawValue })
            {
                bands.append(
                    Band(
                        phase: phase.rawValue, lines: lines(phase), moments: moments(phase.rawValue)
                    ))
            }
            self.bands = bands
        }

        static func gapText(_ offset: SymptomOffset) -> String? {
            guard offset.kind != SymptomOffset.unknownKind, let ms = offset.ms else { return nil }
            let seconds = Int((Double(ms) / 1000).rounded())
            if offset.kind == SymptomOffset.exactKind && ms <= 500 {
                return String(localized: "Same Time")
            }
            let text =
                seconds >= 3600
                ? DurationDigits.text(seconds: seconds)
                : String(format: "%d:%02d", seconds / 60, seconds % 60)
            return offset.kind == SymptomOffset.approximateKind
                ? String(localized: "~\(text) Later") : String(localized: "\(text) Later")
        }
    }

    /// The whole seizure top to bottom (F-314): a phase-coloured line with a node per band and per
    /// moment; ★ on the first sign; "~" for an approximate time. On a wide screen the moments
    /// alternate sides of the line. With VoiceOver it is a plain list, read in order.
    struct AuraSeizureTimeline: View {
        let data: AuraTimelineData
        @Environment(\.horizontalSizeClass) private var sizeClass
        @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

        var body: some View {
            if voiceOver {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(data.bands) { band in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(Self.title(band.phase)).font(.headline).accessibilityAddTraits(
                                .isHeader)
                            ForEach(band.lines, id: \.self) { Text($0) }
                            ForEach(band.moments) { moment in
                                Text(Self.spoken(moment))
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(data.bands) { band in bandView(band) }
                }
            }
        }

        private func bandView(_ band: AuraTimelineData.Band) -> some View {
            let color = AuraPhase(rawValue: band.phase)?.color ?? .gray
            let wide = sizeClass == .regular
            return VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Image(systemName: "circle.fill").foregroundStyle(color).accessibilityHidden(
                        true)
                    Text(Self.title(band.phase)).font(.headline).accessibilityAddTraits(.isHeader)
                }
                ForEach(band.lines, id: \.self) { line in
                    Text(line).padding(.leading, 30)
                }
                ForEach(Array(band.moments.enumerated()), id: \.element.id) { index, moment in
                    HStack(alignment: .top, spacing: 8) {
                        if wide && index.isMultiple(of: 2) == false { Spacer(minLength: 30) }
                        momentCard(moment, color: color)
                            .frame(maxWidth: wide ? 360 : .infinity, alignment: .leading)
                        if wide && index.isMultiple(of: 2) { Spacer(minLength: 0) }
                    }
                    .padding(.leading, wide ? 0 : 30)
                }
            }
            .padding(.vertical, 8)
            .overlay(alignment: .leading) {
                Rectangle().fill(color).frame(width: 3).padding(.leading, 8).padding(.top, 28)
                    .accessibilityHidden(true)
            }
        }

        private func momentCard(_ moment: AuraTimelineData.Moment, color: Color) -> some View {
            VStack(alignment: .leading, spacing: 4) {
                if let gap = moment.gap { Text(gap).font(.footnote.weight(.semibold)) }
                ForEach(moment.symptoms) { symptom in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(symptom.isFirst ? "★ \(symptom.text)" : symptom.text)
                            .fixedSize(horizontal: false, vertical: true)
                        if let area = symptom.area { Text(area).font(.footnote) }
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            .accessibilityElement(children: .combine)
        }

        static func title(_ phase: String) -> LocalizedStringKey {
            AuraPhase(rawValue: phase)?.title ?? "\(phase)"
        }

        static func spoken(_ moment: AuraTimelineData.Moment) -> String {
            let names = moment.symptoms.map { symptom in
                var text =
                    symptom.isFirst
                    ? String(localized: "First sign: \(symptom.text)") : symptom.text
                if let area = symptom.area { text += ", \(area)" }
                return text
            }.joined(separator: "; ")
            return [moment.gap, names].compactMap { $0 }.joined(separator: ", ")
        }
    }
#endif
