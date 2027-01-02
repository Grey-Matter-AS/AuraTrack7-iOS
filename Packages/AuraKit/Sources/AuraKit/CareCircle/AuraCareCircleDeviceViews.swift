// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraNotify
    import AuraSync
    import SwiftUI
    import UniformTypeIdentifiers

    struct AuraCareCircleDeviceRow: View {
        let device: CareCircleDevice
        let isThis: Bool

        var body: some View {
            HStack(spacing: 12) {
                Image(systemName: Self.symbol(device.platform))
                    .font(.title2)
                    .frame(width: 32)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: device.name.isEmpty ? String(localized: "Device") : device.name)
                    if isThis {
                        Text("This Device").font(.footnote)
                    } else if device.removed {
                        Text("Removed").font(.footnote)
                    }
                }
            }
            .frame(minHeight: 44)
        }

        static func symbol(_ platform: String) -> String {
            switch platform {
            case "ipad": "ipad"
            case "watch": "applewatch"
            default: "iphone"
            }
        }
    }

    /// The relay choices with the plain statement of what passes through whom (N17, relay.md).
    struct AuraRelayChoices: View {
        @Binding var choices: CareCircleChoices

        var body: some View {
            if AuraRelayConfig.isAvailable {
                Toggle("Alerts Through the Relay", isOn: $choices.relayOn)
                    .accessibilityIdentifier("aura.careCircle.relay")
            } else {
                LabeledContent(
                    "Alerts Through the Relay", value: String(localized: "Not Yet Available"))
            }
            Text(
                "When a recording starts on one device, the others are alerted, even away from home. The alert is sealed on this device: Apple's push service and the AuraTrack7 relay pass it on without being able to read it, and the relay keeps nothing. Apple sees which device receives it and when."
            )
            .font(.footnote)
            Toggle("Include the Person's Name", isOn: $choices.namesInAlerts)
                .accessibilityIdentifier("aura.careCircle.names")
            Toggle("Include Where It Happened", isOn: $choices.alertLocation)
                .accessibilityIdentifier("aura.careCircle.location")
            Text(
                "Off unless you turn them on. The name and the place are sealed in the alert, so only your Care Circle's devices can read them, and they show on their Lock Screens."
            )
            .font(.footnote)
        }
    }

    /// The Care Circle's choices, changed later.
    struct AuraCareCircleChoicesView: View {
        @Bindable var model: AuraAppModel
        @Bindable var careCircle: AuraCareCircleModel

        var body: some View {
            AuraRelayChoices(
                choices: Binding(
                    get: { careCircle.choices },
                    set: { new in Task { await careCircle.setChoices(new) } }))
        }
    }

    /// One device: its name, whose alerts it gets, and removing it.
    struct AuraCareCircleDeviceView: View {
        @Bindable var model: AuraAppModel
        @Bindable var careCircle: AuraCareCircleModel
        let deviceId: String
        @Environment(\.dismiss) private var dismiss
        @State private var askRemove = false
        @State private var problem: String?
        @State private var name = ""

        private var device: CareCircleDevice? { careCircle.devices.first { $0.id == deviceId } }
        private var isThis: Bool { deviceId == careCircle.deviceId }

        var body: some View {
            List {
                if let device {
                    Section {
                        if isThis {
                            TextField("Name", text: $name)
                                .onSubmit { rename() }
                                .accessibilityIdentifier("aura.careCircleDevice.name")
                        } else {
                            LabeledContent("Name", value: device.name)
                        }
                        if let met = careCircle.peers[deviceId] {
                            LabeledContent(
                                "Last Synced",
                                value: Date(timeIntervalSince1970: Double(met.lastMetMs) / 1000)
                                    .formatted(date: .abbreviated, time: .shortened))
                        }
                    }
                    belongsTo
                    if isThis { thisDeviceSettings }
                    Section("Alerts on This Device") {
                        Toggle(
                            "Alerts",
                            isOn: Binding(
                                get: { device.alerts },
                                set: { on in
                                    Task { await careCircle.update(deviceId) { $0.alerts = on } }
                                }
                            ))
                        ForEach(model.patients) { person in
                            Toggle(
                                auraDisplayName(person),
                                isOn: Binding(
                                    get: {
                                        device.follows.contains("*")
                                            || device.follows.contains(person.id)
                                    },
                                    set: { on in follow(person.id, on) }))
                        }
                    }
                    if !isThis {
                        Section {
                            Button("Remove This Device", role: .destructive) { askRemove = true }
                                .accessibilityIdentifier("aura.careCircleDevice.remove")
                        } footer: {
                            Text(
                                "A removed device keeps what it already has but cannot read anything new, because the Care Circle changes its keys."
                            )
                        }
                    }
                    if let problem { Section { Text(problem) } }
                }
            }
            .navigationTitle(device?.name ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { name = device?.name ?? "" }
            .onDisappear { if isThis { rename() } }
            .confirmationDialog(
                "Remove \(device?.name ?? "")?", isPresented: $askRemove, titleVisibility: .visible
            ) {
                Button("Remove", role: .destructive) {
                    Task {
                        problem = await careCircle.remove(deviceId)
                        if problem == nil { dismiss() }
                    }
                }
                .accessibilityIdentifier("aura.careCircleDevice.removeConfirm")
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This cannot be undone. To use the device again, it must join again.")
            }
        }

        /// Belongs To (D-35): changed here only, by a device that decides.
        @ViewBuilder private var belongsTo: some View {
            Section {
                if careCircle.mayChangeBelongsTo {
                    NavigationLink {
                        AuraBelongsToView(model: model, careCircle: careCircle, deviceId: deviceId)
                    } label: {
                        LabeledContent("Belongs To", value: belongsToText)
                    }
                    .accessibilityIdentifier("aura.careCircleDevice.belongsTo")
                } else {
                    LabeledContent("Belongs To", value: belongsToText)
                }
                if careCircle.ownPatient(of: deviceId) != nil {
                    Toggle(
                        "Emergency Phone",
                        isOn: Binding(
                            get: { careCircle.isEmergencyPhone(deviceId) },
                            set: { on in
                                Task { problem = await careCircle.setEmergencyPhone(deviceId, on) }
                            })
                    )
                    .disabled(!careCircle.mayChangeBelongsTo)
                    .accessibilityIdentifier("aura.careCircleDevice.emergency")
                }
                Text(
                    verbatim: AuraCircleWording.doing(
                        deviceId, model: model, careCircle: careCircle)
                )
                .font(.footnote)
            } footer: {
                Text(
                    "An emergency phone stays with the person for others to use, such as a babysitter. It holds all of the person's records."
                )
                .foregroundStyle(Color.primary)
            }
        }

        private var belongsToText: String {
            if let own = careCircle.ownPatient(of: deviceId) {
                return String(
                    localized: "\(careCircle.personName(own, patients: model.patients))'s Own")
            }
            let people = careCircle.peopleUsing(deviceId)
            if people.isEmpty { return String(localized: "Not Set") }
            let names = AuraCircleWording.names(people, model: model, careCircle: careCircle)
            return String(localized: "Caregiver Device (\(names))")
        }

        /// This device's own settings, moved here from Settings (D-35): Recording Mode, reading
        /// Apple Health (own devices only) and what shows without unlocking.
        @ViewBuilder private var thisDeviceSettings: some View {
            AuraRecordingModeSection(
                selection: Binding(
                    get: { model.settings.string("recordingMode") },
                    set: { model.set("recordingMode", .string($0)) }),
                identifier: "aura.settings.recordingMode")
            if let own = careCircle.ownPatient(of: deviceId) {
                let name = careCircle.personName(own, patients: model.patients)
                Section {
                    Toggle(
                        "Read From Apple Health",
                        isOn: Binding(
                            get: { model.settings.bool("readsHealth") },
                            set: { on in
                                Task {
                                    if on { await AuraHealthReader.request() }
                                    await model.setSetting("readsHealth", .bool(on))
                                }
                            })
                    )
                    .disabled(!AuraHealthReader.isAvailable)
                    .accessibilityIdentifier("aura.settings.health")
                } footer: {
                    Text(
                        "Fills in \(name)'s check-in from State of Mind and, if used, Cycle Tracking. Only on \(name)'s own device. The app only reads from Health and never writes to it."
                    )
                    .foregroundStyle(Color.primary)
                }
            }
            Section {
                Toggle(
                    "First-Aid Card on the Lock Screen",
                    isOn: Binding(
                        get: { model.settings.bool("planOnLockScreen") },
                        set: { model.set("planOnLockScreen", .bool($0)) })
                )
                .accessibilityIdentifier("aura.plan.lockScreen")
                Toggle("Show the Last Entry in Widgets", isOn: $model.showInWidgets)
                    .accessibilityIdentifier("aura.settings.widgets")
            } header: {
                AuraSectionHeader("Without Unlocking")
            } footer: {
                Text(
                    "The first-aid card shows the emergency plan to anyone who picks up this device. Widgets show only when the last seizure was and how long it lasted, and are hidden while this device is locked."
                )
                .foregroundStyle(Color.primary)
            }
        }

        private func rename() {
            let clean = AuraCareCircleModel.clean(name)
            guard clean != device?.name else { return }
            Task { await careCircle.update(deviceId) { $0.name = clean } }
        }

        private func follow(_ person: String, _ on: Bool) {
            let everyone = model.patients.map(\.id)
            Task {
                await careCircle.update(deviceId) { device in
                    var list = device.follows.contains("*") ? everyone : device.follows
                    if on { list.append(person) } else { list.removeAll { $0 == person } }
                    let unique = Array(Set(list)).sorted()
                    device.follows = Set(unique) == Set(everyone) ? ["*"] : unique
                }
            }
        }
    }

    /// Care Circle Up to Date? (F-1104): each device's last sync and what it has not received.
    struct AuraCareCircleStatusView: View {
        @Bindable var careCircle: AuraCareCircleModel

        var body: some View {
            List {
                ForEach(careCircle.others) { device in
                    Section {
                        if let met = careCircle.peers[device.id] {
                            LabeledContent(
                                "Last Met",
                                value: Date(timeIntervalSince1970: Double(met.lastMetMs) / 1000)
                                    .formatted(date: .abbreviated, time: .shortened))
                            let count = careCircle.changesSince[device.id] ?? 0
                            Label(
                                count == 0
                                    ? String(localized: "Up to date")
                                    : String(localized: "Not yet received: \(count) changes"),
                                systemImage: count == 0 ? "checkmark.circle" : "clock")
                            if !met.conflicts.isEmpty {
                                Text(
                                    "Last time, \(met.conflicts.count) details had been changed on both devices. The later change was kept."
                                )
                                .font(.footnote)
                            }
                            if met.refused > 0 {
                                Text("\(met.refused) records from it could not be read.")
                                    .font(.footnote)
                            }
                        } else {
                            Label("Not met yet", systemImage: "clock")
                        }
                    } header: {
                        Text(verbatim: device.name)
                    }
                }
                if careCircle.others.isEmpty {
                    Text("No other devices yet.")
                }
            }
            .navigationTitle("Care Circle Up to Date?")
            .navigationBarTitleDisplayMode(.inline)
            .refreshable { await careCircle.reload() }
        }
    }

    /// Add a Device (F-1101): the invite's QR code and PIN; without Wi-Fi, scan the new device's code.
    struct AuraAddDeviceView: View {
        let model: AuraAppModel
        @Bindable var careCircle: AuraCareCircleModel
        @Environment(\.dismiss) private var dismiss
        @State private var noNetwork = false
        @State private var answerCode: String?
        @State private var problem: String?
        /// Who will use the new device (care-circle.md rule 16); chosen before the code shows.
        @State private var person: String?
        @State private var emergency = false
        @State private var started = false

        /// The people this device may add a device for: its own people; patients it decides for;
        /// caregivers without a device, when it decides for anyone.
        private var choices: [(id: String, name: String)] {
            var result: [(id: String, name: String)] = []
            for id in careCircle.myPeople.sorted() {
                result.append((id, careCircle.personName(id, patients: model.patients)))
            }
            for patient in model.patients
            where careCircle.decidesHere(for: patient.id)
                && !careCircle.myPeople.contains(patient.id) && !careCircle.isUndecided(patient.id)
            {
                result.append((patient.id, auraDisplayName(patient)))
            }
            if careCircle.decidesForAnyone {
                for caregiver in careCircle.knownCaregivers
                where !careCircle.myPeople.contains(caregiver.id)
                    && (careCircle.sharing?.activeDevices(of: caregiver.id).isEmpty ?? true)
                {
                    result.append(caregiver)
                }
            }
            return result
        }

        private var isPatient: Bool {
            guard let person else { return false }
            return model.patients.contains { $0.id == person }
        }

        var body: some View {
            Form {
                if !started && careCircle.myPeople.isEmpty {
                    // Belongs To comes first: it decides whom it may add a device for.
                    Section {
                        NavigationLink {
                            AuraBelongsToView(
                                model: model, careCircle: careCircle, deviceId: careCircle.deviceId)
                        } label: {
                            AuraRowLabel(title: "Belongs To", systemImage: "iphone")
                        }
                        .accessibilityIdentifier("aura.addDevice.whoUses")
                    } footer: {
                        Text(
                            "First choose who this device belongs to, then who the new one belongs to."
                        )
                        .foregroundStyle(Color.primary)
                    }
                } else if !started {
                    Section {
                        Picker("Belongs To", selection: $person) {
                            Text("Choose").tag(String?.none)
                            ForEach(choices, id: \.id) { choice in
                                Text(choice.name).tag(String?.some(choice.id))
                            }
                        }
                        .accessibilityIdentifier("aura.addDevice.person")
                        if isPatient {
                            Toggle("Emergency Phone", isOn: $emergency)
                                .accessibilityIdentifier("aura.addDevice.emergency")
                        }
                    } footer: {
                        Text(
                            isPatient && emergency
                                ? "An emergency phone stays with the person for others to use, such as a babysitter. It holds all of the person's records."
                                : "The new device holds what this person may see. Add a Caregiver on the Care Circle page first if they are not listed."
                        )
                        .foregroundStyle(Color.primary)
                    }
                    Section {
                        Button("Show the Code") {
                            started = true
                            Task {
                                await careCircle.startInvite(
                                    for: person, emergency: emergency && isPatient)
                            }
                        }
                        .disabled(person == nil)
                        .accessibilityIdentifier("aura.addDevice.show")
                    }
                } else if let joined = careCircle.joinedName {
                    Section {
                        Label("\(joined) joined the Care Circle.", systemImage: "checkmark.circle")
                    }
                } else if let answerCode {
                    Section("Show This to the New Device") {
                        AuraQRCodeImage(text: answerCode, label: "Answer code for the new device")
                            .frame(maxWidth: .infinity)
                    }
                } else if let invite = careCircle.invite {
                    Section {
                        AuraQRCodeImage(text: invite.text, label: "Care Circle code")
                            .frame(maxWidth: .infinity)
                        LabeledContent("PIN") {
                            Text(verbatim: invite.pin)
                                .font(.title.monospacedDigit())
                                .accessibilityIdentifier("aura.addDevice.pin")
                        }
                    } footer: {
                        Text(
                            "On the new device, tap Join a Care Circle on the welcome screen, or go to Settings > Care Circle > Join a Care Circle. Scan this code and type the PIN. The code is valid for 10 minutes."
                        )
                    }
                    Section {
                        Toggle("No Shared Wi-Fi", isOn: $noNetwork)
                            .accessibilityIdentifier("aura.addDevice.noNetwork")
                        if noNetwork {
                            AuraQRScanner { text in
                                Task {
                                    let (accept, issue) = await careCircle.answer(scanned: text)
                                    answerCode = accept
                                    problem = issue
                                }
                                return true
                            }
                        }
                    }
                }
                if let problem { Section { Text(problem) } }
            }
            .navigationTitle("Add a Device")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        Task { await careCircle.cancelInvite() }
                        dismiss()
                    }
                    .keyboardShortcut(.defaultAction)
                }
            }
            .onAppear {
                // Before the Care Circle's rules apply, the code shows at once.
                if !careCircle.sharesInCareCircle {
                    started = true
                    Task { await careCircle.startInvite() }
                }
            }
        }
    }

    /// Join a Care Circle (F-1101): scan the member's code, type its PIN; over Wi-Fi, or by QR codes.
    struct AuraCareCircleJoinView: View {
        let model: AuraAppModel
        @Bindable var careCircle: AuraCareCircleModel
        @Environment(\.dismiss) private var dismiss
        /// A person without a name whose records are already here (a seizure timed before set-up):
        /// named before joining, so the Care Circle knows whose they are.
        @State private var unnamedName = ""

        private var unnamed: Patient? {
            model.patients.first { AuraPersonForm.oneLine($0.name).isEmpty }
        }

        private var needsName: Bool {
            unnamed != nil && AuraPersonForm.oneLine(unnamedName).isEmpty
        }
        @State private var inviteText: String?
        @State private var pin = ""
        @State private var name = AuraCareCircleModel.defaultName
        @State private var working = false
        @State private var problem: String?
        @State private var requestCode: String?

        var body: some View {
            Form {
                if inviteText == nil {
                    Section {
                        AuraQRScanner { text in
                            guard JoinInvite(text: text) != nil else {
                                problem = String(
                                    localized: "This is not a Care Circle code from AuraTrack7.")
                                return false
                            }
                            inviteText = text
                            problem = nil
                            return true
                        }
                    } header: {
                        Text("Scan the Code")
                    } footer: {
                        Text(
                            "On a device already in the Care Circle, go to Settings > Care Circle > Add a Device."
                        )
                    }
                } else if let requestCode {
                    Section("Show This to the Other Device") {
                        AuraQRCodeImage(text: requestCode, label: "Joining code")
                            .frame(maxWidth: .infinity)
                    }
                    Section("Then Scan Its Answer") {
                        AuraQRScanner { text in
                            Task {
                                problem = await careCircle.completeJoin(scanned: text, name: name)
                                if problem == nil { dismiss() }
                            }
                            return true
                        }
                    }
                } else {
                    if unnamed != nil {
                        Section {
                            TextField("Name", text: $unnamedName)
                                .textContentType(.name)
                                .accessibilityIdentifier("aura.join.personName")
                        } header: {
                            AuraSectionHeader("Whose Records Are These?")
                        } footer: {
                            Text(
                                "Records on this device belong to a person without a name. Name them before joining, so the Care Circle knows whose they are."
                            )
                            .foregroundStyle(Color.primary)
                        }
                    }
                    Section {
                        TextField("PIN", text: $pin)
                            .keyboardType(.numberPad)
                            .textContentType(.oneTimeCode)
                            .accessibilityIdentifier("aura.join.pin")
                        TextField("Name of This Device", text: $name)
                            .accessibilityIdentifier("aura.join.name")
                    } footer: {
                        Text("The PIN is on the other device's screen.")
                    }
                    Section {
                        Button {
                            Task { await join() }
                        } label: {
                            HStack {
                                Text("Join")
                                if working { ProgressView() }
                            }
                        }
                        .disabled(working || needsName)
                        .accessibilityIdentifier("aura.join.go")
                        Button("No Shared Wi-Fi: Use QR Codes") {
                            Task {
                                guard await nameUnnamed() else { return }
                                requestCode = await careCircle.joinRequestCode(
                                    invite: inviteText ?? "", pin: pin, name: name)
                            }
                        }
                        .disabled(needsName)
                        .accessibilityIdentifier("aura.join.qr")
                    }
                }
                if let problem {
                    Section { Text(problem).accessibilityIdentifier("aura.join.problem") }
                }
            }
            .navigationTitle("Join a Care Circle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .keyboardShortcut(.cancelAction)
                }
            }
        }

        /// Saves the name typed for the unnamed person, if there is one.
        private func nameUnnamed() async -> Bool {
            guard var person = unnamed else { return true }
            person.name = AuraPersonForm.oneLine(unnamedName)
            guard await model.updatePatient(person) else {
                problem = String(
                    localized: "This could not be saved. Nothing was changed. Try again.")
                return false
            }
            return true
        }

        private func join() async {
            guard pin.count == 6, pin.allSatisfy(\.isNumber) else {
                problem = String(localized: "Type the 6-digit PIN shown on the other device.")
                return
            }
            working = true
            guard await nameUnnamed() else {
                working = false
                return
            }
            problem = await careCircle.join(invite: inviteText ?? "", pin: pin, name: name)
            working = false
            if problem == nil { dismiss() }
        }
    }

    /// Update by QR Code or File (F-1105).
    struct AuraCareCircleUpdateView: View {
        @Bindable var careCircle: AuraCareCircleModel
        @Environment(\.dismiss) private var dismiss
        @State private var fileURL: URL?
        @State private var codes: [String] = []
        @State private var page = 0
        @State private var collector = SyncUpdate.Collector()
        @State private var scanning = false
        @State private var importing = false
        @State private var result: String?

        var body: some View {
            Form {
                Section {
                    if let fileURL {
                        ShareLink(item: fileURL) {
                            Label("Share the Update File", systemImage: "square.and.arrow.up")
                        }
                        .accessibilityIdentifier("aura.update.share")
                    } else {
                        Button("Make an Update File") {
                            Task { fileURL = await careCircle.makeUpdateFile() }
                        }
                        .accessibilityIdentifier("aura.update.makeFile")
                    }
                    Button("Open an Update File") { importing = true }
                        .accessibilityIdentifier("aura.update.openFile")
                } header: {
                    Text("File")
                } footer: {
                    Text(
                        "Everything on this device, sealed with the Care Circle's key. Send it by AirDrop, Messages or Files. Only your Care Circle's devices can open it."
                    )
                }
                Section {
                    if codes.isEmpty {
                        Button("Show QR Codes") {
                            Task {
                                codes = await careCircle.makeUpdateCodes()
                                page = 0
                            }
                        }
                        .accessibilityIdentifier("aura.update.showCodes")
                    } else {
                        AuraQRCodeImage(
                            text: codes[page], label: "Update code \(page + 1) of \(codes.count)"
                        )
                        .frame(maxWidth: .infinity)
                        HStack {
                            Button("Previous") { page = max(0, page - 1) }
                                .disabled(page == 0)
                            Spacer()
                            Text("\(page + 1) of \(codes.count)")
                            Spacer()
                            Button("Next") { page = min(codes.count - 1, page + 1) }
                                .disabled(page == codes.count - 1)
                        }
                        .buttonStyle(.bordered)
                    }
                    Toggle("Scan QR Codes", isOn: $scanning)
                        .accessibilityIdentifier("aura.update.scan")
                    if scanning {
                        if collector.total > 0 {
                            Text("Scanned \(collector.count) of \(collector.total)")
                        }
                        AuraQRScanner { text in
                            guard collector.add(text) else { return false }
                            if collector.isComplete {
                                let done = collector
                                Task {
                                    result = await careCircle.openUpdate(codes: done)
                                    scanning = false
                                    collector = SyncUpdate.Collector()
                                }
                                return true
                            }
                            return false
                        }
                    }
                } header: {
                    Text("QR Codes")
                } footer: {
                    Text("The changes of the last 7 days, in as many codes as they need.")
                }
                if let result {
                    Section { Text(result).accessibilityIdentifier("aura.update.result") }
                }
            }
            .navigationTitle("Update")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .keyboardShortcut(.defaultAction)
                }
            }
            .fileImporter(
                isPresented: $importing,
                allowedContentTypes: [
                    UTType(filenameExtension: SyncUpdate.fileExtension) ?? .data, .data,
                ]
            ) { picked in
                if case .success(let url) = picked {
                    Task { result = await careCircle.openUpdate(file: url) }
                }
            }
        }
    }
#endif
