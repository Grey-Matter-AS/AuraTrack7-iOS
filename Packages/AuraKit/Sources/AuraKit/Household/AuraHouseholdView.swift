// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AuraModel
    import AuraNotify
    import AuraSync
    import SwiftUI
    import UniformTypeIdentifiers

    /// Settings → Household (N16, F-1101 to F-1106): make or join a household, its devices, syncing,
    /// updates by QR code or file, and what syncing can and cannot do.
    struct AuraHouseholdView: View {
        @Bindable var model: AuraAppModel
        @Bindable var household: AuraHouseholdModel
        @State private var sheet: Sheet?
        @State private var askLeave = false

        enum Sheet: String, Identifiable {
            case create, join, add, update
            var id: String { rawValue }
        }

        var body: some View {
            List {
                switch household.phase {
                case .loading:
                    ProgressView()
                case .none:
                    notSet
                case .removed:
                    removed
                case .member:
                    member
                }
                Section("How Syncing Works") {
                    Text(
                        "Your household's devices share their records directly when they are on the same Wi-Fi, sealed with keys only your household has. Nothing goes to a server. AuraTrack7 looks for them for about a minute when you open it, and after a recording is saved."
                    )
                    Text(
                        "A closed app cannot be woken to sync. Devices that have been apart catch up when they meet again, or with an update by QR code or file."
                    )
                    Text(
                        "Your iPhone asks once to find devices on your local network. AuraTrack7 uses it only to reach your household's devices; without it, use QR codes and files."
                    )
                }
                .font(.callout)
            }
            .navigationTitle("Household")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $sheet) { which in
                NavigationStack {
                    switch which {
                    case .create: AuraHouseholdCreateView(household: household)
                    case .join: AuraHouseholdJoinView(household: household)
                    case .add: AuraAddDeviceView(household: household)
                    case .update: AuraHouseholdUpdateView(household: household)
                    }
                }
            }
            .confirmationDialog(
                "Leave the Household on This Device?", isPresented: $askLeave,
                titleVisibility: .visible
            ) {
                Button("Leave the Household", role: .destructive) {
                    Task { await household.leave() }
                }
                .accessibilityIdentifier("aura.household.leaveConfirm")
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(
                    "This device forgets the household's keys and stops syncing. Every record on it stays. The other devices still list it until one of them removes it."
                )
            }
        }

        @ViewBuilder private var notSet: some View {
            Section {
                Text(
                    "A household is the iPhones, iPads and Apple Watches that record for the same people. Their records stay the same on every device."
                )
                Button("Make a Household") { sheet = .create }
                    .accessibilityIdentifier("aura.household.create")
                Button("Join a Household") { sheet = .join }
                    .accessibilityIdentifier("aura.household.join")
            }
            if let note = household.note { Section { Text(note) } }
        }

        @ViewBuilder private var removed: some View {
            Section {
                Label(
                    "This device was removed from the household. It keeps what it had but gets nothing new.",
                    systemImage: "person.crop.circle.badge.xmark")
                Button("Leave the Household", role: .destructive) { askLeave = true }
                    .accessibilityIdentifier("aura.household.leave")
            }
        }

        @ViewBuilder private var member: some View {
            Section {
                Button {
                    Task { await household.search(for: 60) }
                } label: {
                    HStack {
                        Label("Sync Now", systemImage: "arrow.triangle.2.circlepath")
                        Spacer()
                        if household.searching { ProgressView() }
                    }
                }
                .disabled(household.searching)
                .accessibilityIdentifier("aura.household.sync")
                if let note = household.note {
                    Text(note).accessibilityIdentifier("aura.household.note")
                }
                NavigationLink {
                    AuraHouseholdStatusView(household: household)
                } label: {
                    Label("Household Up to Date?", systemImage: "checklist")
                }
                .accessibilityIdentifier("aura.household.status")
            }
            Section("Devices") {
                ForEach(household.devices.filter { !$0.removed }) { device in
                    NavigationLink {
                        AuraHouseholdDeviceView(
                            model: model, household: household, deviceId: device.id)
                    } label: {
                        AuraHouseholdDeviceRow(
                            device: device, isThis: device.id == household.deviceId)
                    }
                    .accessibilityIdentifier("aura.household.device")
                }
                Button("Add a Device") { sheet = .add }
                    .accessibilityIdentifier("aura.household.add")
            }
            if !household.removedDevices.isEmpty {
                Section("Removed") {
                    ForEach(household.removedDevices) { device in
                        AuraHouseholdDeviceRow(device: device, isThis: false)
                    }
                }
            }
            Section("Alerts to Other Devices") {
                AuraHouseholdChoicesView(model: model, household: household)
            }
            Section {
                Button("Update by QR Code or File") { sheet = .update }
                    .accessibilityIdentifier("aura.household.update")
            } footer: {
                Text("For devices that cannot meet on the same Wi-Fi.")
            }
            Section {
                Button("Leave the Household", role: .destructive) { askLeave = true }
                    .accessibilityIdentifier("aura.household.leave")
            }
        }
    }

    struct AuraHouseholdDeviceRow: View {
        let device: HouseholdDevice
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

    /// Making a household: this device's name and the household's choices, asked once.
    struct AuraHouseholdCreateView: View {
        @Bindable var household: AuraHouseholdModel
        @Environment(\.dismiss) private var dismiss
        @State private var name = AuraHouseholdModel.defaultName
        @State private var choices = HouseholdChoices()
        @State private var problem: String?

        var body: some View {
            Form {
                Section("This Device") {
                    TextField("Name", text: $name)
                        .accessibilityIdentifier("aura.household.name")
                }
                Section("Alerts to Caregivers Away From Home") {
                    AuraRelayChoices(choices: $choices)
                }
                if let problem { Section { Text(problem) } }
            }
            .navigationTitle("Make a Household")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Make") {
                        Task {
                            problem = await household.create(name: name, choices: choices)
                            if problem == nil { dismiss() }
                        }
                    }
                    .accessibilityIdentifier("aura.household.make")
                }
            }
        }
    }

    /// The relay choices with the plain statement of what passes through whom (N17, relay.md).
    struct AuraRelayChoices: View {
        @Binding var choices: HouseholdChoices

        var body: some View {
            if AuraRelayConfig.isAvailable {
                Toggle("Alerts Through the Relay", isOn: $choices.relayOn)
                    .accessibilityIdentifier("aura.household.relay")
            } else {
                LabeledContent(
                    "Alerts Through the Relay", value: String(localized: "Not Yet Available"))
            }
            Text(
                "When a recording starts on one device, the others are alerted, even away from home. The alert is sealed on this device: Apple's push service and the AuraTrack7 relay pass it on without being able to read it, and the relay keeps nothing. Apple sees which device receives it and when."
            )
            .font(.footnote)
            Toggle("Include the Person's Name", isOn: $choices.namesInAlerts)
                .accessibilityIdentifier("aura.household.names")
            Toggle("Include Where It Happened", isOn: $choices.alertLocation)
                .accessibilityIdentifier("aura.household.location")
            Text(
                "Off unless you turn them on. The name and the place are sealed in the alert, so only your household's devices can read them, and they show on their Lock Screens."
            )
            .font(.footnote)
        }
    }

    /// The household's choices, changed later.
    struct AuraHouseholdChoicesView: View {
        @Bindable var model: AuraAppModel
        @Bindable var household: AuraHouseholdModel

        var body: some View {
            AuraRelayChoices(
                choices: Binding(
                    get: { household.choices },
                    set: { new in Task { await household.setChoices(new) } }))
        }
    }

    /// One device: its name, whose alerts it gets, and removing it.
    struct AuraHouseholdDeviceView: View {
        @Bindable var model: AuraAppModel
        @Bindable var household: AuraHouseholdModel
        let deviceId: String
        @Environment(\.dismiss) private var dismiss
        @State private var askRemove = false
        @State private var problem: String?
        @State private var name = ""

        private var device: HouseholdDevice? { household.devices.first { $0.id == deviceId } }
        private var isThis: Bool { deviceId == household.deviceId }

        var body: some View {
            List {
                if let device {
                    Section {
                        if isThis {
                            TextField("Name", text: $name)
                                .onSubmit { rename() }
                                .accessibilityIdentifier("aura.householdDevice.name")
                        } else {
                            LabeledContent("Name", value: device.name)
                        }
                        if let met = household.peers[deviceId] {
                            LabeledContent(
                                "Last Synced",
                                value: Date(timeIntervalSince1970: Double(met.lastMetMs) / 1000)
                                    .formatted(date: .abbreviated, time: .shortened))
                        }
                    }
                    Section("Alerts on This Device") {
                        Toggle(
                            "Alerts",
                            isOn: Binding(
                                get: { device.alerts },
                                set: { on in
                                    Task { await household.update(deviceId) { $0.alerts = on } }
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
                                .accessibilityIdentifier("aura.householdDevice.remove")
                        } footer: {
                            Text(
                                "A removed device keeps what it already has, but can read nothing new: the household gets new keys."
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
                        problem = await household.remove(deviceId)
                        if problem == nil { dismiss() }
                    }
                }
                .accessibilityIdentifier("aura.householdDevice.removeConfirm")
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This cannot be undone. To use it again, it joins again.")
            }
        }

        private func rename() {
            let clean = AuraHouseholdModel.clean(name)
            guard clean != device?.name else { return }
            Task { await household.update(deviceId) { $0.name = clean } }
        }

        private func follow(_ person: String, _ on: Bool) {
            let everyone = model.patients.map(\.id)
            Task {
                await household.update(deviceId) { device in
                    var list = device.follows.contains("*") ? everyone : device.follows
                    if on { list.append(person) } else { list.removeAll { $0 == person } }
                    let unique = Array(Set(list)).sorted()
                    device.follows = Set(unique) == Set(everyone) ? ["*"] : unique
                }
            }
        }
    }

    /// Household Up to Date? (F-1104): each device's last sync and what it has not received.
    struct AuraHouseholdStatusView: View {
        @Bindable var household: AuraHouseholdModel

        var body: some View {
            List {
                ForEach(household.others) { device in
                    Section {
                        if let met = household.peers[device.id] {
                            LabeledContent(
                                "Last Met",
                                value: Date(timeIntervalSince1970: Double(met.lastMetMs) / 1000)
                                    .formatted(date: .abbreviated, time: .shortened))
                            let count = household.changesSince[device.id] ?? 0
                            Label(
                                count == 0
                                    ? String(localized: "Up to date")
                                    : String(localized: "Not yet received: \(count) changes"),
                                systemImage: count == 0 ? "checkmark.circle" : "clock")
                            if !met.conflicts.isEmpty {
                                Text(
                                    "Last time, \(met.conflicts.count) details had been changed on both devices; the later change was kept."
                                )
                                .font(.footnote)
                            }
                            if met.refused > 0 {
                                Text("\(met.refused) records from it could not be taken in.")
                                    .font(.footnote)
                            }
                        } else {
                            Label("Not met yet", systemImage: "clock")
                        }
                    } header: {
                        Text(verbatim: device.name)
                    }
                }
                if household.others.isEmpty {
                    Text("No other devices yet.")
                }
            }
            .navigationTitle("Household Up to Date?")
            .navigationBarTitleDisplayMode(.inline)
            .refreshable { await household.reload() }
        }
    }

    /// Add a Device (F-1101): the invite's QR code and PIN; without Wi-Fi, scan the new device's code.
    struct AuraAddDeviceView: View {
        @Bindable var household: AuraHouseholdModel
        @Environment(\.dismiss) private var dismiss
        @State private var noNetwork = false
        @State private var answerCode: String?
        @State private var problem: String?

        var body: some View {
            Form {
                if let joined = household.joinedName {
                    Section {
                        Label("\(joined) joined the household.", systemImage: "checkmark.circle")
                    }
                } else if let answerCode {
                    Section("Show This to the New Device") {
                        AuraQRCodeImage(text: answerCode, label: "Answer code for the new device")
                            .frame(maxWidth: .infinity)
                    }
                } else if let invite = household.invite {
                    Section {
                        AuraQRCodeImage(text: invite.text, label: "Household code")
                            .frame(maxWidth: .infinity)
                        LabeledContent("PIN") {
                            Text(verbatim: invite.pin)
                                .font(.title.monospacedDigit())
                                .accessibilityIdentifier("aura.addDevice.pin")
                        }
                    } footer: {
                        Text(
                            "On the new device: Settings, Household, Join a Household. Scan this code and type the PIN. Valid for 10 minutes."
                        )
                    }
                    Section {
                        Toggle("No Shared Wi-Fi", isOn: $noNetwork)
                            .accessibilityIdentifier("aura.addDevice.noNetwork")
                        if noNetwork {
                            AuraQRScanner { text in
                                Task {
                                    let (accept, issue) = await household.answer(scanned: text)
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
                        Task { await household.cancelInvite() }
                        dismiss()
                    }
                }
            }
            .task { await household.startInvite() }
        }
    }

    /// Join a Household (F-1101): scan the member's code, type its PIN; over Wi-Fi, or by QR codes.
    struct AuraHouseholdJoinView: View {
        @Bindable var household: AuraHouseholdModel
        @Environment(\.dismiss) private var dismiss
        @State private var inviteText: String?
        @State private var pin = ""
        @State private var name = AuraHouseholdModel.defaultName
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
                                    localized: "This is not a household code from AuraTrack7.")
                                return false
                            }
                            inviteText = text
                            problem = nil
                            return true
                        }
                    } header: {
                        Text("Scan the Code")
                    } footer: {
                        Text("On a device of the household: Settings, Household, Add a Device.")
                    }
                } else if let requestCode {
                    Section("Show This to the Other Device") {
                        AuraQRCodeImage(text: requestCode, label: "Joining code")
                            .frame(maxWidth: .infinity)
                    }
                    Section("Then Scan Its Answer") {
                        AuraQRScanner { text in
                            Task {
                                problem = await household.completeJoin(scanned: text, name: name)
                                if problem == nil { dismiss() }
                            }
                            return true
                        }
                    }
                } else {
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
                        .disabled(working)
                        .accessibilityIdentifier("aura.join.go")
                        Button("No Shared Wi-Fi: Use QR Codes") {
                            Task {
                                requestCode = await household.joinRequestCode(
                                    invite: inviteText ?? "", pin: pin, name: name)
                            }
                        }
                        .accessibilityIdentifier("aura.join.qr")
                    }
                }
                if let problem {
                    Section { Text(problem).accessibilityIdentifier("aura.join.problem") }
                }
            }
            .navigationTitle("Join a Household")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
        }

        private func join() async {
            guard pin.count == 6, pin.allSatisfy(\.isNumber) else {
                problem = String(localized: "Type the 6-digit PIN shown on the other device.")
                return
            }
            working = true
            problem = await household.join(invite: inviteText ?? "", pin: pin, name: name)
            working = false
            if problem == nil { dismiss() }
        }
    }

    /// Update by QR Code or File (F-1105).
    struct AuraHouseholdUpdateView: View {
        @Bindable var household: AuraHouseholdModel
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
                            Task { fileURL = await household.makeUpdateFile() }
                        }
                        .accessibilityIdentifier("aura.update.makeFile")
                    }
                    Button("Open an Update File") { importing = true }
                        .accessibilityIdentifier("aura.update.openFile")
                } header: {
                    Text("File")
                } footer: {
                    Text(
                        "Everything on this device, sealed with the household's key. Send it by AirDrop, Messages or Files; only your household's devices can open it."
                    )
                }
                Section {
                    if codes.isEmpty {
                        Button("Show QR Codes") {
                            Task {
                                codes = await household.makeUpdateCodes()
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
                                    result = await household.openUpdate(codes: done)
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
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .fileImporter(
                isPresented: $importing,
                allowedContentTypes: [
                    UTType(filenameExtension: SyncUpdate.fileExtension) ?? .data, .data,
                ]
            ) { picked in
                if case .success(let url) = picked {
                    Task { result = await household.openUpdate(file: url) }
                }
            }
        }
    }
#endif
