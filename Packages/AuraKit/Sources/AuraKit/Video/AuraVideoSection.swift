// SPDX-License-Identifier: GPL-3.0-or-later WITH AdditionRef-AuraTrack7-AppStore-Exception

#if os(iOS)
    import AVFoundation
    import AVKit
    import AuraModel
    import AuraRules
    import CoreTransferable
    import PhotosUI
    import SwiftUI
    import UniformTypeIdentifiers

    /// A movie picked from Photos, copied to a temporary file the app owns.
    struct AuraPickedMovie: Transferable {
        let url: URL

        static var transferRepresentation: some TransferRepresentation {
            FileRepresentation(contentType: .movie) { movie in
                SentTransferredFile(movie.url)
            } importing: { received in
                let copy = FileManager.default.temporaryDirectory.appendingPathComponent(
                    "picked-\(UUID().uuidString).\(received.file.pathExtension.isEmpty ? "mov" : received.file.pathExtension)"
                )
                try FileManager.default.copyItem(at: received.file, to: copy)
                return AuraPickedMovie(url: copy)
            }
        }
    }

    /// The seizure's video on its detail screen (F-209): play, share (a deliberate act, through
    /// the share sheet), delete after a question; "On another device" when another device keeps
    /// it; a plain notice when the file is gone. Without a video: add one from Photos or Files,
    /// copied into the protected folder.
    struct AuraVideoSection: View {
        let model: AuraAppModel
        let seizure: SeizureRecord
        @State private var place: VideoRules.Place?
        @State private var playing = false
        @State private var confirmDelete = false
        @State private var pickedItem: PhotosPickerItem?
        @State private var importingFile = false
        @State private var working = false
        @State private var problem: LocalizedStringKey?

        var body: some View {
            VStack(alignment: .leading, spacing: 10) {
                Text("Video").font(.headline).accessibilityAddTraits(.isHeader)
                switch place {
                case .here?:
                    if let video = seizure.video, let url = model.videoURL(video) {
                        Text(
                            "\(DurationDigits.text(seconds: video.durationSec)) long, filmed \(Date(timeIntervalSince1970: Double(video.startMs) / 1000).formatted(date: .omitted, time: .standard))"
                        )
                        HStack(spacing: 10) {
                            Button("Play", systemImage: "play.fill") { playing = true }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.large)
                                .accessibilityIdentifier("aura.detail.video.play")
                            ShareLink(item: url) {
                                Label("Share", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.large)
                            .accessibilityIdentifier("aura.detail.video.share")
                            Button("Delete Video", systemImage: "trash", role: .destructive) {
                                confirmDelete = true
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.bordered)
                            .controlSize(.large)
                            .accessibilityIdentifier("aura.detail.video.delete")
                        }
                        .sheet(isPresented: $playing) {
                            NavigationStack {
                                VideoPlayer(player: AVPlayer(url: url))
                                    .ignoresSafeArea(edges: .bottom)
                                    .navigationTitle("Video")
                                    .navigationBarTitleDisplayMode(.inline)
                                    .toolbar {
                                        ToolbarItem(placement: .confirmationAction) {
                                            Button("Done") { playing = false }
                                                .keyboardShortcut(.defaultAction)
                                        }
                                    }
                            }
                        }
                    }
                case .otherDevice?:
                    Label("On another device", systemImage: "iphone.and.arrow.forward")
                        .accessibilityIdentifier("aura.detail.video.elsewhere")
                    Text(
                        "The video is on another device in the Care Circle. It is sent to this person's devices and to the devices of their linked caregivers."
                    )
                case .missing?:
                    Label(
                        "The video file is no longer on this device.",
                        systemImage: "exclamationmark.triangle"
                    )
                    .accessibilityIdentifier("aura.detail.video.missing")
                    Button("Remove the Link", role: .destructive) { confirmDelete = true }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                case .none?:
                    HStack(spacing: 10) {
                        PhotosPicker(selection: $pickedItem, matching: .videos) {
                            Label("From Photos", systemImage: "photo.on.rectangle")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                        .accessibilityIdentifier("aura.detail.video.photos")
                        Button("From Files", systemImage: "folder") { importingFile = true }
                            .buttonStyle(.bordered)
                            .controlSize(.large)
                            .accessibilityIdentifier("aura.detail.video.files")
                    }
                    .disabled(working)
                    if AuraDevice.isPad {
                        Text(
                            "Or drag a video here from Files or Photos. A copy is kept in AuraTrack7 on this device. Videos are never included in a backup."
                        )
                    } else {
                        Text(
                            "A copy is kept in AuraTrack7 on this device. Videos are never included in a backup."
                        )
                    }
                case nil:
                    ProgressView()
                }
                if let problem { Text(problem) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // A video dragged in from Files or Photos (N19 S5), as From Files does: only while
            // the seizure has none, and one at a time. A photo is not taken in.
            .dropDestination(
                for: AuraPickedMovie.self, isEnabled: place == VideoRules.Place.none && !working
            ) {
                movies, _ in
                guard let movie = movies.first else { return }
                Task {
                    working = true
                    defer { working = false }
                    await add(movie.url, copy: false)
                }
            }
            .task(id: "\(model.revision)-\(seizure.video?.fileName ?? "")") {
                place = await model.videoPlace(seizure)
            }
            .confirmationDialog(
                "Delete this video?", isPresented: $confirmDelete, titleVisibility: .visible
            ) {
                Button("Delete Video", role: .destructive) {
                    Task {
                        if !(await model.deleteVideo(seizureId: seizure.id)) {
                            problem = "This could not be deleted. Nothing was changed. Try again."
                        }
                    }
                }
                Button("Keep", role: .cancel) {}
            } message: {
                Text("The seizure is kept. The video cannot be recovered.")
            }
            .onChange(of: pickedItem) { _, item in
                guard let item else { return }
                Task {
                    working = true
                    defer {
                        working = false
                        pickedItem = nil
                    }
                    guard let movie = try? await item.loadTransferable(type: AuraPickedMovie.self)
                    else {
                        problem = "The video could not be added. Nothing was changed."
                        return
                    }
                    await add(movie.url, copy: false)
                }
            }
            .fileImporter(isPresented: $importingFile, allowedContentTypes: [.movie]) { result in
                guard case .success(let url) = result else { return }
                Task {
                    working = true
                    defer { working = false }
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    await add(url, copy: true)
                }
            }
        }

        private func add(_ url: URL, copy: Bool) async {
            let asset = AVURLAsset(url: url)
            let duration = (try? await asset.load(.duration).seconds) ?? 0
            // When it was filmed, from the file; else the seizure's Start.
            let created = try? await asset.load(.creationDate)?.load(.dateValue)
            let startMs =
                created.map { Int64($0.timeIntervalSince1970 * 1000) } ?? seizure.start.atMs
            let ok = await model.attachVideo(
                seizureId: seizure.id, file: url, startMs: startMs,
                durationSec: Int(duration.rounded()), copy: copy)
            problem = ok ? nil : "The video could not be added. Nothing was changed."
        }
    }
#endif
