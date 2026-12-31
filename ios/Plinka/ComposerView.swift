import SwiftUI
import UIKit
import StoreKit
import AVFoundation
import CoreText
import UniformTypeIdentifiers

struct ComposerView: View {
    @StateObject private var store = SongStore()
    @StateObject private var audio = PlinkaAudio()
    @Environment(\.scenePhase) private var scenePhase
    @State private var showHome = true
    @State private var studioVisible = !StudioOpening.hasPlayed
    @State private var audioInterrupted = false
    @State private var confirmClear = false
    @State private var showSongMenu = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.requestReview) private var requestReview
    @State private var parentCheck = false
    @State private var parentApproved = false
    @State private var showSettings = false
    @State private var settingsPath: [SettingsRoute] = []
    @State private var showSongs = false
    @State private var showSamples = false
    @State private var showImport = false
    @State private var openImportAfterSettingsDismiss = false
    @State private var openExportAfterSettingsDismiss = false
    @State private var showProjectExport = false
    @State private var projectExportDocument: PlukiProjectDocument?
    @State private var projectExportFilename = "Pluki Project"
    @State private var projectExportError: String?
    @State private var importedSong: Song?
    @State private var confirmImport = false
    @State private var importError: String?
    @State private var showSave = false
    @State private var showRename = false
    @State private var renameTitle = ""
    @FocusState private var renameFocused: Bool
    @State private var showVideoExport = false
    @State private var saveTitle = ""
    @FocusState private var saveNameFocused: Bool
    @State private var openTile: Instrument?
    @State private var variants = UserDefaults.standard.dictionary(forKey: "instrumentTileChoices") as? [String: String] ?? [:]
    @State private var soundGroup: SoundGroup = .instruments

    #if DEBUG
    @State private var visualStage = "starting"
    #endif

    private var versionLabel: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        return "Version \(version) · Build \(build)"
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Keep the composer mounted so Home/Continue preserves its scroll position.
                composerContent
                    .opacity(showHome ? 0 : 1)
                    .allowsHitTesting(!studioVisible && !showHome && !showSongMenu)
                    .disabled(studioVisible || showHome || showSongMenu)
                    .accessibilityElement(children: (studioVisible || showHome || showSongMenu) ? .ignore : .contain)
                    .accessibilityHidden(studioVisible || showHome || showSongMenu)
                if showHome && !studioVisible {
                    homeScreen(size: geometry.size)
                        .accessibilityHidden(showSongMenu)
                }
                if studioVisible {
                    ZStack {
                        Color("StudioLaunchBackground").ignoresSafeArea()
                        Image("PebblesoftLogo").resizable().scaledToFit()
                            .frame(width: min(520, geometry.size.width * 0.82))
                            .accessibilityLabel("Pebblesoft Apps")
                    }
                    .transition(.opacity)
                    .task(id: scenePhase == .active) {
                        guard scenePhase == .active else { return }
                        if !StudioOpening.hasPlayed {
                            StudioOpening.hasPlayed = true
                            audio.playStudioIdent()
                            try? await Task.sleep(for: .milliseconds(1220))
                        }
                        guard !Task.isCancelled else { return }
                        audio.stopStudioIdent()
                        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.24)) { studioVisible = false }
                    }
                }
                if showSongMenu {
                    songMenuOverlay(size: geometry.size)
                        .transition(.opacity)
                }
            }
        }
        // Artwork fills the scene, while interactive controls stay inside the
        // system-provided safe region (asymmetric on iPhone Duo when closed).
        .background { StudioBackdrop() }
        .preferredColorScheme(.light)
        .foregroundStyle(PlukiStyle.ink)
        .overlay(alignment: .topLeading) {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--visual-tour") {
                Text(visualStage).font(.system(size: 1)).opacity(0.01)
                    .accessibilityIdentifier("visual-stage")
            }
            #endif
        }
        .task {
            store.choose(activeVariant(store.chosen))
            if scenePhase == .active {
                ReviewMilestone.recordDay()
            }
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("--parent-keypad-check") {
                store.openSample(SampleSong.all[0])
                showHome = false
                showVideoExport = true
            }
            if ProcessInfo.processInfo.arguments.contains("--editor-check") {
                store.openSample(SampleSong.all[0])
                showHome = false
            }
            if ProcessInfo.processInfo.arguments.contains("--orchestra-check") {
                store.song = Song(notes: [MusicNote(step: 0, row: 4, instrument: .chicken),
                                          MusicNote(step: 1, row: 5, instrument: .robot)])
                showHome = false
            }
            if ProcessInfo.processInfo.arguments.contains("--indicator-check") {
                store.song = .indicatorExample
                showHome = false
            }
            if ProcessInfo.processInfo.arguments.contains("--note-sound-check") {
                store.song = Song(notes: [MusicNote(step: 0, row: 4, instrument: .violin)])
                showHome = false
            }
            if ProcessInfo.processInfo.arguments.contains("--thumbnail-check") {
                for (title, sound) in [("Moonlit Strings", Instrument.violin), ("Pocket Parade", .kick)] {
                    guard store.newSong() else { continue }
                    store.choose(sound)
                    for step in 0..<4 { _ = store.tap(step: step * 2, row: 6 - step) }
                    _ = store.saveSong(named: title)
                }
                showHome = false
                showSongs = true
            }
            await runVisualTourIfRequested()
            #endif
        }
        .onChange(of: shouldPlayTheme, initial: true) { _, allowed in
            if allowed { audio.startHomeTheme() }
            else { audio.stopHomeTheme(fade: !showSongs && !showSamples && scenePhase == .active && !audioInterrupted) }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { note in
            guard let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else { return }
            audioInterrupted = type == AVAudioSession.InterruptionType.began.rawValue
            if audioInterrupted {
                audio.stopStudioIdent()
                audio.suspendPlayback()
            }
        }
        .fullScreenCover(isPresented: $showRename, onDismiss: { renameFocused = false }) { renameSongSheet }
        .sheet(isPresented: $showSettings, onDismiss: {
            settingsPath = []
            // Present Files after dismissing the parent sheet, never over it.
            if openImportAfterSettingsDismiss {
                openImportAfterSettingsDismiss = false
                if scenePhase == .active { showImport = true }
            } else if openExportAfterSettingsDismiss {
                openExportAfterSettingsDismiss = false
                if scenePhase == .active { showProjectExport = true }
            }
        }) { settings }
        .sheet(isPresented: $showSongs) { savedSongsView }
        .sheet(isPresented: $showSamples) { samplesView }
        .fileExporter(isPresented: $showProjectExport,
                      document: projectExportDocument,
                      contentType: PlukiProjectDocument.contentType,
                      defaultFilename: projectExportFilename) { result in
            if case .failure(let error) = result,
               (error as NSError).code != NSUserCancelledError {
                projectExportError = error.localizedDescription
            }
            projectExportDocument = nil
        }
        .fileImporter(isPresented: $showImport,
                      allowedContentTypes: [UTType(importedAs: "com.pebblesoftapps.pluki.song"), .json],
                      allowsMultipleSelection: false) { result in
            receiveSongFile(result)
        }
        .alert("Import song?", isPresented: $confirmImport) {
            Button("Import and open") {
                if let song = importedSong, store.importSong(song) {
                    audio.stop()
                    showHome = false
                }
                importedSong = nil
            }
            Button("Cancel", role: .cancel) { importedSong = nil }
        } message: {
            Text("Open \(importedSong?.title ?? "this song") as a new saved song? Any unsaved work will be kept as a separate saved copy.")
        }
        .alert("Could not import song", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK") { importError = nil }
        } message: { Text(importError ?? "") }
        .alert("Could not export project", isPresented: Binding(get: { projectExportError != nil },
                                                                 set: { if !$0 { projectExportError = nil } })) {
            Button("OK") { projectExportError = nil }
        } message: { Text(projectExportError ?? "") }

        .sheet(isPresented: $showVideoExport) { SongVideoExportView(song: store.song) }
        .fullScreenCover(isPresented: $showSave, onDismiss: { saveNameFocused = false }) { saveSongSheet }
        .alert("Saved songs", isPresented: Binding(get: { store.libraryError != nil }, set: { if !$0 { store.libraryError = nil } })) {
            Button("OK") { store.libraryError = nil }
        } message: { Text(store.libraryError ?? "") }
        .alert("Clear all notes?", isPresented: $confirmClear) {
            Button("Clear notes", role: .destructive) {
                audio.stop()
                store.clear()
                dismissSongMenu()
            }
            Button("Cancel", role: .cancel) { dismissSongMenu() }
        } message: {
            Text("This will remove every note from the current song.")
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                ReviewMilestone.recordDay()
            } else {
                audio.stopHomeTheme(fade: false)
            }
            if phase != .active {
                audio.stopStudioIdent()
                audio.stopLibraryPreview()
            }
            if phase == .background {
                audio.suspendPlayback()
                parentApproved = false
                openImportAfterSettingsDismiss = false
                openExportAfterSettingsDismiss = false
                settingsPath.removeAll()
            }
        }
    }

    private var shouldPlayTheme: Bool {
        showHome && !studioVisible && !showSongs && !showSamples && !showSettings &&
            !showImport && !showProjectExport && !confirmImport && audio.previewID == nil && !audioInterrupted && scenePhase == .active
    }

    private func receiveSongFile(_ result: Result<[URL], Error>) {
        do {
            guard let url = try result.get().first else { return }
            let granted = url.startAccessingSecurityScopedResource()
            defer { if granted { url.stopAccessingSecurityScopedResource() } }
            // Read at most the limit plus one byte; do not trust the file's declared size.
            let handle = try FileHandle(forReadingFrom: url)
            defer { try? handle.close() }
            let data = try handle.read(upToCount: PlukiSongFile.maximumBytes + 1) ?? Data()
            importedSong = try PlukiSongFile.decode(data)
            confirmImport = true
        } catch {
            importedSong = nil
            if (error as NSError).code != NSUserCancelledError {
                importError = error.localizedDescription
            }
        }
    }

    private var renameSongSheet: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Song name", text: $renameTitle)
                        .focused($renameFocused)
                        .submitLabel(.done)
                        .onSubmit { finishRenamingSong() }
                        .accessibilityIdentifier("rename-song-name")
                } header: {
                    Text("Song name")
                } footer: {
                    Text("Updates the current song title. Use Save song to keep it in your saved projects.")
                }
            }
            .studioPage()
            .navigationTitle("Rename song")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showRename = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { finishRenamingSong() }.fontWeight(.semibold)
                }
            }
            .task {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
                renameFocused = true
            }
        }
        .interactiveDismissDisabled()
    }

    private func beginRenamingSong() {
        audio.pause()
        if showSongMenu { dismissSongMenu() }
        renameTitle = store.song.title
        showRename = true
    }

    private func finishRenamingSong() {
        let title = renameTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        store.song.title = title.isEmpty ? "Untitled Song" : String(title.prefix(80))
        renameFocused = false
        showRename = false
    }

    private var saveSongSheet: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Song name", text: $saveTitle)
                        .focused($saveNameFocused)
                        .submitLabel(.done)
                        .onSubmit { finishSavingSong() }
                        .accessibilityIdentifier("save-song-name")
                } header: {
                    Text("Song name")
                } footer: {
                    Text("Keep this song on this device. Use a different name to save a new copy.")
                }
            }
            .studioPage()
            .navigationTitle("Save song")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showSave = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { finishSavingSong() }
                        .fontWeight(.semibold)
                }
            }
            .task {
                // Focus after the sheet has attached its text field to the window.
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
                saveNameFocused = true
            }
        }
        .interactiveDismissDisabled()
    }

    private func finishSavingSong() {
        _ = store.saveSong(named: saveTitle)
        saveNameFocused = false
        showSave = false
    }

    private var composerContent: some View {
        GeometryReader { geometry in
            // Medium-width, near-square windows can use the compact controls and
            // beat spacing while giving their extra height to the score.
            let size = geometry.size
            let square = (580..<900).contains(size.width) && size.height >= 500
                && size.height <= size.width * 1.25
            let short = size.height < 500 || square
            let narrow = geometry.size.width < (short ? 780 : 900)
            // Small iPhone landscape has enough width for one toolbar row but
            // not enough height for the old stacked toolbar and nine pitches.
            let compactLandscape = size.height < 500 && size.width >= 540
            let padding: CGFloat = short ? 8 : 16
            let gap: CGFloat = short ? 8 : 12
            let toolbar: CGFloat = compactLandscape ? 52 : (narrow ? 108 : (short ? 52 : 72))

            let tray: CGFloat = short ? 138 : 212
            let priorTray: CGFloat = short ? 104 : 154
            let staffHeight = max(100, geometry.size.height - 2 * padding - 2 * gap - toolbar - tray)
            VStack(spacing: gap) {
                toolbarView(width: size.width, narrow: narrow, short: short,
                            compactLandscape: compactLandscape)
                    .frame(height: toolbar)
                StaffView(store: store, audio: audio, height: staffHeight, noteHeight: staffHeight + tray - priorTray, short: short,
                          compactPhone: size.width < 440 && !short)
                    .id(store.sessionID)
                    .frame(height: staffHeight)
                instrumentTray(short: short)
                    .frame(height: tray)
            }
            .padding(padding)
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
            .background { StudioBackdrop() }
            .clipped()
        }
    }

    private func homeBrand(height: CGFloat) -> some View {
        VStack(spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: "music.note").foregroundStyle(PlukiStyle.green)
                Text("pluki!").tracking(-2)
            }.font(.system(size: height < 110 ? 34 : 48, weight: .black, design: .rounded))
                .accessibilityLabel("Pluki")
            Text("Your little music studio").font(.system(.headline, design: .rounded))
            ZStack(alignment: .bottom) {
                Ellipse().fill(PlukiStyle.ink.opacity(0.09))
                    .frame(width: height * 0.54, height: max(4, height * 0.045))
                PlukiMascot(dancing: audio.homeIsPlaying, beat: audio.homeBeat)
                    .frame(width: height * 0.92, height: height)
            }.padding(.top, 5)
        }
    }

    private func homeScreen(size: CGSize) -> some View {
        let wide = size.height < 500 && size.width >= 540
        let hero = min(240, max(92, size.height * (wide ? 0.37 : 0.25)))
        return ScrollView {
            Group {
                if wide {
                    HStack(spacing: 28) {
                        homeBrand(height: hero)
                        homeMenu.frame(maxWidth: 360)
                    }
                } else {
                    VStack(spacing: min(26, size.height * 0.027)) {
                        homeBrand(height: hero)
                        homeMenu.frame(maxWidth: 420)
                    }
                }
            }
            .padding(18).frame(maxWidth: .infinity, minHeight: size.height)
        }.scrollBounceBehavior(.basedOnSize)
    }

    private var homeMenu: some View {
        VStack(spacing: 12) {
            Button {
                if store.hasMeaningfulDraft { showHome = false } else { startNewSong() }
            } label: {
                Label("Make Music", systemImage: "play.fill")
                    .font(.system(.title, design: .rounded, weight: .bold))
                    .foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 64)
                    .studioSurface(PlukiStyle.green, radius: 32)
            }
            .accessibilityIdentifier("home-primary-action")
            .accessibilityHint(store.hasMeaningfulDraft ? "Continue your current song" : "Create a new melody")
            HStack(spacing: 12) {
                homeTile("My Songs", symbol: "folder.fill", surface: PlukiStyle.honey, ink: Color(red: 0.66, green: 0.36, blue: 0.01)) {
                    audio.stop(); showSongs = true
                }
                homeTile("Sample Songs", symbol: "music.note.list", surface: PlukiStyle.lavender, ink: Color(red: 0.42, green: 0.25, blue: 0.66)) {
                    audio.stop(); showSamples = true
                }
            }
            HStack {
                if store.hasMeaningfulDraft {
                    Button { startNewSong() } label: { Label("New song", systemImage: "plus").padding(.horizontal, 12).frame(minHeight: 44).studioSurface(radius: 22) }
                }
                Spacer()
                Button { showSettings = true } label: {
                    Label("Help & About", systemImage: "info.circle.fill")
                        .padding(.horizontal, 12).frame(minHeight: 44).studioSurface(radius: 22)
                }
            }.font(.system(.footnote, design: .rounded, weight: .semibold))
        }.buttonStyle(StudioPress())
    }

    private func homeTile(_ title: String, symbol: String, surface: Color, ink: Color,
                          action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 30, weight: .semibold)).foregroundStyle(ink)
                Text(title).font(.system(.headline, design: .rounded, weight: .bold))
            }
            .padding(8).frame(maxWidth: .infinity, minHeight: 82).studioSurface(surface, radius: 22)
        }
    }

    private func songMenuOverlay(size: CGSize) -> some View {
        let wide = size.width >= 600 && size.height < 480
        return ZStack {
            PlukiStyle.mint.opacity(0.45)
                .contentShape(Rectangle())
                .onTapGesture { dismissSongMenu() }
                .accessibilityHidden(true)
            ScrollView {
                VStack(spacing: 6) {
                    HStack {
                        Text("Song menu").font(.system(.title2, design: .rounded, weight: .bold))
                        Spacer()
                        Button { dismissSongMenu() } label: {
                            Image(systemName: "xmark").font(.headline)
                                .frame(width: 44, height: 44)
                                .background(PlukiStyle.blue.opacity(0.12), in: Circle())
                        }.accessibilityLabel("Close menu")
                    }.padding(.horizontal, 6)
                    Button(action: beginRenamingSong) {
                        HStack {
                            Text(store.song.title).lineLimit(2).multilineTextAlignment(.leading)
                            Spacer(minLength: 8)
                            Image(systemName: "pencil")
                        }
                        .font(.system(.headline, design: .rounded))
                        .padding(12)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(PlukiStyle.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(StudioPress())
                    .accessibilityLabel("Rename song, \(store.song.title)")
                    .accessibilityIdentifier("rename-song")
                    if let prompt = store.sampleChallenge(in: SampleSong.all) {
                        MusicalChallengeHint(prompt: prompt)
                            .accessibilityElement(children: .combine)
                            .accessibilityIdentifier("song-challenge")
                    }
                    if wide {
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 3) {
                            navigationActions(inSong: true)
                        }
                    } else {
                        navigationActions(inSong: true)
                    }
                    Divider().padding(.horizontal, 12)
                    songMenuRow("Back to home", icon: "house.fill", color: .orange) {
                        audio.pause()
                        showHome = true
                    }
                }.padding(14)
            }
            .frame(width: min(wide ? 650 : 360, size.width - 24), height: min(640, max(100, size.height - 24)))
            .background(PlukiStyle.paper, in: RoundedRectangle(cornerRadius: 28))
            .overlay(RoundedRectangle(cornerRadius: 28).strokeBorder(.white.opacity(0.65)))
            .shadow(color: PlukiStyle.ink.opacity(0.12), radius: 8, y: 4)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
            .accessibilityAction(.escape) { dismissSongMenu() }
        }
    }

    @ViewBuilder
    private func navigationActions(inSong: Bool) -> some View {
        songMenuRow("New song", icon: "plus.circle.fill", color: PlukiStyle.green) {
            startNewSong()
        }
        songMenuRow("Open song", icon: "folder.fill", color: .orange) {
            audio.stop(); showSongs = true
        }
        if inSong {
            songMenuRow("Save song", icon: "square.and.arrow.down.fill", color: PlukiStyle.green) {
                saveTitle = store.song.title; showSave = true
            }
        }
        if inSong {
            songMenuRow("Restart playback", icon: "backward.end.fill", color: PlukiStyle.blue) {
                audio.stop(); audio.start(store.song)
            }
            .disabled(store.song.notes.isEmpty)
            // Keep the menu mounted while presenting the system confirmation:
            // dismissing the presenting surface first dropped alerts on iPhone SE.
            songMenuRow("Clear all notes", icon: "trash", color: .red, dismissFirst: false) {
                confirmClear = true
            }
            .disabled(audio.isPlaying || store.song.notes.isEmpty)
            songMenuRow("Export video", icon: "video.fill", color: .pink) {
                audio.stop(); showVideoExport = true
            }
            .disabled(store.song.notes.isEmpty)
        }
        songMenuRow("Samples", icon: "music.note.list", color: .purple) {
            audio.stop(); showSamples = true
        }
        songMenuRow("Help & About", icon: "info.circle.fill", color: PlukiStyle.blue) {
            showSettings = true
        }
    }

    private func startNewSong() {
        guard store.newSong() else { return }
        audio.stop()
        soundGroup = .instruments
        openTile = nil
        store.choose(activeVariant(.piano))
        showHome = false
    }

    private func toolbarView(width: CGFloat, narrow: Bool, short: Bool,
                             compactLandscape: Bool) -> some View {
        Group {
            if compactLandscape {
                HStack(spacing: 6) {
                    editorTitle(compact: true, showWordmark: width >= 740)
                    transport(showRestart: false)
                    editButtons(showClear: false)
                    tempo(compact: true).frame(width: 98)
                }
            } else if narrow {
                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        editorTitle(compact: width < 540 || short, showWordmark: width >= 540)
                        editButtons(spacing: width < 350 ? 0 : 4)
                    }
                    .padding(.horizontal, width < 350 ? -8 : 0)
                    HStack(spacing: 8) {
                        transport()
                        tempo(compact: true)
                    }
                }
            } else {
                HStack(spacing: short ? 8 : 12) {
                    editorTitle(compact: short || width < 1024, showWordmark: true)
                    transport()
                    tempo(compact: short)
                        .frame(maxWidth: short ? 140 : (width < 1024 ? 170 : 240))
                    editButtons()
                }
            }
        }
    }

    // Only the title flexes on small screens. Keep the existing toolbar height,
    // the note grid and the transport hit targets independent of the song name.
    private func editorTitle(compact: Bool, showWordmark: Bool) -> some View {
        let hidden = showHome || showSongs || showSamples || studioVisible
        return Button(action: beginRenamingSong) {
            HStack(spacing: 0) {
                PlukiMascot(dancing: !hidden && audio.isPlaying && !audio.isPaused && audio.previewID == nil,
                            beat: audio.playbackBeat, finished: hidden ? nil : audio.finishedAt, calm: hidden)
                    .frame(width: compact ? 23 : 36, height: compact ? 35 : 46)
                if showWordmark {
                    Text("pluki!").tracking(-1)
                        .font(.system(size: compact ? 18 : 27, weight: .black, design: .rounded))
                        .fixedSize()
                    Capsule().fill(PlukiStyle.ink.opacity(0.16))
                        .frame(width: 1, height: compact ? 20 : 26)
                        .padding(.horizontal, compact ? 6 : 10)
                }
                Text(verbatim: store.song.title)
                    .font(.system(size: compact ? 15 : 18, weight: .semibold, design: .rounded))
                    .foregroundStyle(PlukiStyle.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
                    .truncationMode(.tail)
                    .multilineTextAlignment(.leading)
                    .frame(minWidth: 0, alignment: .leading)
            }
            .padding(.horizontal, compact ? 5 : 10)
            .frame(minHeight: 44)
            .studioSurface(radius: 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(StudioPress())
        .accessibilityIdentifier("editor-song-title")
        .accessibilityLabel(Text(verbatim: store.song.title))
        .accessibilityHint("Rename song")
        .frame(maxWidth: showWordmark ? 420 : 240, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func transport(showRestart: Bool = true) -> some View {
        HStack(spacing: 6) {
            if showRestart {
                tool("backward.end.fill", title: "Restart", disabled: store.song.notes.isEmpty) {
                    audio.stop(); audio.start(store.song)
                }
            }
            Button { audio.playOrPause(store.song) } label: {
                Image(systemName: audio.isPlaying && !audio.isPaused ? "pause.fill" : "play.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(PlukiStyle.green, in: Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.6), lineWidth: 2))
                    .shadow(color: PlukiStyle.green.opacity(0.3), radius: 4, y: 3)
            }
            .buttonStyle(StudioPress())
            .disabled(store.song.notes.isEmpty)
            .opacity(store.song.notes.isEmpty ? 0.5 : 1)
            .accessibilityLabel(audio.isPaused ? "Resume" : (audio.isPlaying ? "Pause" : "Play"))
            tool("stop.fill", title: "Stop", disabled: !audio.isPlaying) { audio.stop() }
            tool("repeat", title: "Loop", selected: store.song.loop) {
                store.song.loop.toggle()
                audio.updateLoop(store.song)
            }
            .accessibilityValue(store.song.loop ? "On" : "Off")
        }
    }

    private func editButtons(showClear: Bool = true, spacing: CGFloat = 4) -> some View {
        HStack(spacing: spacing) {
            tool("arrow.uturn.backward", title: "Undo", disabled: !store.canUndo || audio.isPlaying) { store.undo() }
            tool("arrow.uturn.forward", title: "Redo", disabled: !store.canRedo || audio.isPlaying) { store.redo() }
            tool(store.erasing ? "eraser.fill" : "eraser", title: "Eraser",
                 disabled: audio.isPlaying, selected: store.erasing) {
                store.erasing.toggle()
                store.selectedID = nil
            }
            .accessibilityValue(store.erasing ? "On" : "Off")
            if showClear {
                if showSongMenu {
                    Color.clear.frame(width: 44, height: 44).accessibilityHidden(true)
                } else {
                    tool("trash", title: "Clear all notes",
                         disabled: audio.isPlaying || store.song.notes.isEmpty) {
                        confirmClear = true
                    }
                }
            }
            tool("line.3.horizontal", title: "Song menu", selected: showSongMenu) {
                audio.pause()
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { showSongMenu.toggle() }
            }
        }
    }

    private func dismissSongMenu() {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { showSongMenu = false }
    }

    private func songMenuRow(_ title: String, icon: String, color: Color,
                             dismissFirst: Bool = true,
                             action: @escaping () -> Void) -> some View {
        Button {
            if dismissFirst { dismissSongMenu() }
            action()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 23, weight: .semibold))
                    .foregroundStyle(color)
                    .frame(width: 46, height: 46)
                    .background(color.opacity(0.13), in: RoundedRectangle(cornerRadius: 14))
                Text(title).font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(PlukiStyle.ink)
                Spacer(minLength: 0)
            }
            .padding(6)
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }.buttonStyle(StudioPress())
    }

    private func openSample(_ sample: SampleSong) {
        guard store.openSample(sample) else {
            showSamples = false // Reveal the recovery failure alert without replacing music.
            return
        }
        audio.stop()
        showHome = false
        showSamples = false
    }

    private var samplesView: some View { library(.samples) }

    private func library(_ collection: SongLibrary.Collection) -> some View {
        SongLibrary(collection: collection, store: store, audio: audio, newSong: {
            audio.stopLibraryPreview()
            startNewSong()
            showSongs = false
        }, openSaved: openSavedSong, openSample: openSample)
    }

    private func openSavedSong(_ saved: SavedSong) {
        guard store.openSong(saved) else {
            showSongs = false // Leave the original song open and surface the error.
            return
        }
        audio.stop()
        showHome = false
        showSongs = false
    }

    private var savedSongsView: some View { library(.saved) }

    private func tool(_ icon: String, title: String, disabled: Bool = false, selected: Bool = false,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 18, weight: .bold))
                .frame(width: 44, height: 44)
                .studioSurface(radius: 14)
                .overlay(RoundedRectangle(cornerRadius: 15)
                    .fill(selected ? PlukiStyle.green.opacity(0.22) : .clear))
                .overlay(RoundedRectangle(cornerRadius: 15)
                    .strokeBorder(selected ? PlukiStyle.green : .clear, lineWidth: 2))
        }
        .buttonStyle(StudioPress()).disabled(disabled).opacity(disabled ? 0.52 : 1)
        .accessibilityLabel(title)
        .accessibilityHidden(showSongMenu || showHome || studioVisible)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func tempo(compact: Bool) -> some View {
        HStack(spacing: 5) {
            VStack(alignment: .leading, spacing: 0) {
                if !compact { Text("Tempo").font(.caption) }
                Text("\(Int(store.song.tempo))").font(.system(size: 13, weight: .bold, design: .rounded)).monospacedDigit()
            }
            Slider(value: $store.song.tempo, in: 65...160, step: 5)
                .tint(PlukiStyle.green).disabled(audio.isPlaying)
                .accessibilityLabel("Tempo").accessibilityValue("\(Int(store.song.tempo)) beats per minute")
        }
        .padding(.horizontal, 8)
        .frame(minWidth: compact ? 82 : 95, maxWidth: compact ? 155 : 240, minHeight: 44)
        .studioSurface(radius: 14)
    }

    private var visibleSounds: [Instrument] {
        Instrument.trayRoots + SoundGroup.animals.instruments + SoundGroup.fun.instruments
    }

    private func activeVariant(_ root: Instrument) -> Instrument {
        guard let raw = variants[root.rawValue], let value = Instrument(rawValue: raw),
              root.variants.contains(value) else { return root }
        return value
    }

    private func selectSound(_ sound: Instrument) {
        openTile = nil
        store.choose(sound)
        audio.preview(MusicNote(step: 0, row: 5, instrument: sound, sound: store.placementSounds[sound]), tempo: store.song.tempo)
    }

    private func variantPanel(_ root: Instrument, short: Bool) -> some View {
        let columns = min(short ? 4 : 3, root.variants.count)
        return LazyVGrid(columns: Array(repeating: GridItem(.fixed(92)), count: columns), spacing: 6) {
            ForEach(root.variants) { sound in
                Button {
                    variants[root.rawValue] = sound.rawValue
                    UserDefaults.standard.set(variants, forKey: "instrumentTileChoices")
                    selectSound(sound)
                } label: {
                    VStack(spacing: 1) {
                        InstrumentSticker(instrument: sound).frame(width: 72, height: 55)
                        Text(sound.label).font(.system(size: 14, weight: .bold, design: .rounded))
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(width: 92, height: 84)
                    .background(activeVariant(root) == sound ? PlukiStyle.selected : .clear,
                                in: RoundedRectangle(cornerRadius: 14))
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(sound.label)
                .accessibilityIdentifier("variant-" + sound.rawValue)
                .accessibilityAddTraits(activeVariant(root) == sound ? [.isSelected] : [])
            }
        }
        .buttonStyle(StudioPress()).foregroundStyle(PlukiStyle.ink)
        .frame(width: CGFloat(columns * 100 - 8)).padding(8)
        .presentationBackground(PlukiStyle.paper)
        .presentationCompactAdaptation(.popover)
    }

    private func instrumentCard(_ root: Instrument, width: CGFloat, short: Bool) -> some View {
        let sound = activeVariant(root)
        let expandable = root.variants.count > 1
        let selected = store.chosen == sound && !store.erasing
        return ZStack(alignment: .topTrailing) {
            Button { selectSound(sound) } label: {
                VStack(spacing: short ? 2 : 3) {
                    InstrumentSticker(instrument: sound).frame(width: short ? 85 : 130, height: short ? 60 : 114)
                    Text(sound.label).font(.system(size: short ? 13 : 15, weight: .bold, design: .rounded))
                        .lineLimit(1).minimumScaleFactor(0.75)
                }
                .frame(width: width, height: short ? 87 : 156).contentShape(Rectangle())
            }
            .accessibilityLabel(sound.label)
            .accessibilityIdentifier("tile-" + root.rawValue)
            .accessibilityAddTraits(selected ? [.isSelected] : [])
            if expandable {
                Button { openTile = root } label: {
                    Image(systemName: "chevron.up.circle")
                        .font(.system(size: 17, weight: .medium)).foregroundStyle(PlukiStyle.blue)
                        .frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel("More " + root.label + " sounds")
                .accessibilityIdentifier("expand-" + root.rawValue)
                .popover(isPresented: Binding(get: { openTile == root }, set: { shown in
                    if !shown && openTile == root { openTile = nil }
                }), attachmentAnchor: .rect(.bounds), arrowEdge: .bottom) { variantPanel(root, short: short) }
            }
        }
        .buttonStyle(StudioPress()).disabled(audio.isPlaying)
        .background(selected ? PlukiStyle.selected : sound.tint.opacity(0.085), in: RoundedRectangle(cornerRadius: 15))
        .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(selected ? PlukiStyle.blue : .clear, lineWidth: 2).allowsHitTesting(false))
        .id(root)
        .background(GeometryReader { card in
            Color.clear.preference(key: SoundPositionKey.self, value: [root: card.frame(in: .named("soundTray")).minX])
        })
    }

    private func instrumentTray(short: Bool) -> some View {
        ScrollViewReader { proxy in
            VStack(spacing: 2) {
                HStack(spacing: 6) {
                    ForEach(SoundGroup.allCases) { group in
                        Button {
                            openTile = nil
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                                proxy.scrollTo(group.instruments[0], anchor: .leading)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: group.icon)
                                    .font(.system(size: short ? 13 : 14, weight: .bold, design: .rounded))
                                    .accessibilityHidden(true)
                                Text(group.rawValue)
                                    .font(.system(size: short ? 13.25 : 14.5, weight: .bold, design: .rounded))
                                    .lineLimit(1).minimumScaleFactor(0.88)
                            }
                                .foregroundStyle(PlukiStyle.ink)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(soundGroup == group ? PlukiStyle.selected : .clear,
                                            in: Capsule())
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(StudioPress())
                        .disabled(audio.isPlaying)
                        .accessibilityAddTraits(soundGroup == group ? [.isSelected] : [])
                    }
                }.padding(.horizontal, 8).padding(.top, short ? 1 : 2)
                GeometryReader { geometry in
                    let cardWidth: CGFloat = short ? 122 : 158
                    let funWidth = CGFloat(SoundGroup.fun.instruments.count) * (cardWidth + 8) - 8
                    let endPadding = max(0, geometry.size.width - 16 - funWidth)
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(visibleSounds) { instrument in
                                instrumentCard(instrument, width: cardWidth, short: short)
                            }
                        }.padding(.horizontal, 8).padding(.vertical, short ? 1 : 3)
                            .padding(.trailing, endPadding)
                    }
                    .accessibilityIdentifier("sound-tray")
                    .coordinateSpace(name: "soundTray")
                    .onPreferenceChange(SoundPositionKey.self) { positions in
                        // The category follows the card nearest the leading edge.
                        if let first = positions.min(by: { abs($0.value - 8) < abs($1.value - 8) })?.key {
                            let visibleGroup = SoundGroup.group(for: first)
                            if visibleGroup != soundGroup { soundGroup = visibleGroup }
                        }
                    }
                    .scrollIndicators(.visible)
                }
            }
            .onChange(of: audio.isPlaying) { _, playing in if playing { openTile = nil } }
            .onChange(of: soundGroup) { _, _ in openTile = nil }
            .onChange(of: showSongMenu) { _, _ in openTile = nil }
            .background(PlukiStyle.paper.opacity(0.96), in: RoundedRectangle(cornerRadius: 22))
        }
    }

    private var soundCredits: String {
        guard let url = Bundle.main.url(forResource: "CREDITS", withExtension: "txt", subdirectory: "Sounds"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return "Sound credits unavailable." }
        return text
    }

    private enum SettingsRoute: Hashable { case contact, parents }

    private var settings: some View {
        NavigationStack(path: $settingsPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    StudioSection {
                        NavigationLink { PlukiHelpView() } label: {
                            StudioRowLabel(title: "How to play & help", symbol: "questionmark.circle.fill", color: PlukiStyle.blue)
                        }
                        Divider()
                        Button { parentApproved = false; parentCheck = true } label: {
                            StudioRowLabel(title: "For parents", symbol: "person.2.fill", color: .indigo)
                        }
                    }
                    if let error = audio.audioError { Text(error).foregroundStyle(.red) }
                    StudioSection(title: "About Pluki") {
                        Text("Developed by").font(.caption).foregroundStyle(.secondary)
                        Image("PebblesoftLogo").resizable().scaledToFit()
                            .frame(maxWidth: 180, maxHeight: 78).accessibilityLabel("Pebblesoft Apps")
                        Text(versionLabel).font(.subheadline).foregroundStyle(.secondary)
                        Divider().padding(.vertical, 4)
                        NavigationLink { PlukiPrivacyView() } label: {
                            StudioRowLabel(title: "Privacy policy", symbol: "hand.raised.fill", color: PlukiStyle.blue)
                        }
                        Divider()
                        NavigationLink {
                            ScrollView { Text(soundCredits).font(.footnote).textSelection(.enabled).padding() }
                                .background(PlukiStyle.paper.ignoresSafeArea()).navigationTitle("Sound credits")
                        } label: {
                            StudioRowLabel(title: "Sound credits", symbol: "music.note", color: .purple)
                        }
                    }
                }.padding(16).frame(maxWidth: 650).frame(maxWidth: .infinity)
            }.buttonStyle(StudioPress())
            .navigationDestination(for: SettingsRoute.self) { route in
                switch route {
                case .contact: PlukiContactView()
                case .parents:
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            Label("Songs stay on this device. You can export a song as a video from the song menu.", systemImage: "internaldrive")
                                .font(.subheadline).padding(12).studioSurface(PlukiStyle.selected)
                            StudioSection(title: "Save & Transfer Projects") {
                                Button {
                                    audio.stop()
                                    do {
                                        projectExportDocument = try PlukiProjectDocument(song: store.song)
                                        projectExportFilename = PlukiProjectDocument.filename(for: store.song.title)
                                        openExportAfterSettingsDismiss = true
                                        showSettings = false
                                    } catch {
                                        projectExportError = error.localizedDescription
                                    }
                                } label: {
                                    StudioRowLabel(title: "Export Pluki Project", symbol: "square.and.arrow.up", color: PlukiStyle.blue)
                                }
                                .disabled(store.song.notes.isEmpty).opacity(store.song.notes.isEmpty ? 0.5 : 1)
                                Divider()
                                Button {
                                    audio.stop()
                                    openImportAfterSettingsDismiss = true
                                    showSettings = false
                                } label: {
                                    StudioRowLabel(title: "Import Pluki Project", symbol: "square.and.arrow.down", color: PlukiStyle.blue)
                                }
                                Text("Save an editable .pluki project to Files or share it with another device. To export a saved song, open it first. An import creates a separate saved copy.")
                                    .font(.footnote).padding(.top, 4)
                            }
                            StudioSection(title: "Contact & support") {
                                NavigationLink(value: SettingsRoute.contact) {
                                    StudioRowLabel(title: "Contact & website", symbol: "envelope.fill", color: PlukiStyle.blue)
                                }
                            }
                        }.padding(16).frame(maxWidth: 650).frame(maxWidth: .infinity)
                    }.buttonStyle(StudioPress())
                    .studioPage()
                    .navigationTitle("For parents")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar { ToolbarItem(placement: .principal) { StudioPageTitle(title: "For parents") } }
                    .task {
                        try? await Task.sleep(for: .seconds(1))
                        guard !Task.isCancelled, scenePhase == .active,
                              settingsPath.last == .parents,
                              ReviewMilestone.takeRequest() else { return }
                        requestReview()
                    }
                }
            }
            .sheet(isPresented: $parentCheck, onDismiss: {
                if parentApproved && scenePhase == .active { settingsPath.append(.parents) }
                parentApproved = false
            }) {
                PlukiParentGate(instruction: "To open the parent area, enter the four numbers in order.") {
                    parentApproved = true
                }
            }
            .studioPage()
            .navigationTitle("Help & About")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .principal) { StudioPageTitle(title: "Help & About") } }
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showSettings = false } } }
        }
        .presentationDetents([.large])
    }
}

// One self-contained editable project file, without cloud accounts or backend.
private struct PlukiProjectDocument: FileDocument {
    static let contentType = UTType(exportedAs: "com.pebblesoftapps.pluki.song", conformingTo: .json)
    static var readableContentTypes: [UTType] { [contentType] }
    static var writableContentTypes: [UTType] { [contentType] }
    let data: Data

    init(song: Song) throws {
        data = try PlukiSongFile.encode(song)
    }

    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        data = try PlukiSongFile.encode(PlukiSongFile.decode(contents))
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }

    static func filename(for title: String) -> String {
        let sanitized = title.replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String((sanitized.isEmpty ? "Pluki Project" : sanitized).prefix(70))
    }
}

private enum SoundGroup: String, CaseIterable, Identifiable {
    case instruments = "Instruments", animals = "Animals", fun = "Fun"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .instruments: return "pianokeys"
        case .animals: return "pawprint.fill"
        case .fun: return "star.fill"
        }
    }
    static func group(for instrument: Instrument) -> SoundGroup {
        allCases.first { $0.instruments.contains(instrument) } ?? .instruments
    }
    var instruments: [Instrument] {
        switch self {
        case .instruments: return Instrument.trayRoots
        case .animals: return Instrument.animals
        case .fun: return Instrument.fun
        }
    }
}

private struct SoundPositionKey: PreferenceKey {
    static let defaultValue: [Instrument: CGFloat] = [:]
    static func reduce(value: inout [Instrument: CGFloat], nextValue: () -> [Instrument: CGFloat]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct PlayingSticker: View {
    let instrument: Instrument
    let active: Bool
    let reduceMotion: Bool
    @State private var bouncing = false

    var body: some View {
        InstrumentSticker(instrument: instrument)
            .scaleEffect(bouncing ? 1.10 : 1.0)
            .task(id: active && !reduceMotion) {
                guard active, !reduceMotion else { bouncing = false; return }
                withAnimation(.easeOut(duration: 0.08)) { bouncing = true }
                try? await Task.sleep(for: .milliseconds(95))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.11)) { bouncing = false }
            }
    }
}

private struct InstrumentSticker: View {
    let instrument: Instrument
    var body: some View {
        Image(instrument.rawValue).resizable().scaledToFit()
            .shadow(color: instrument.tint.opacity(0.12), radius: 1, y: 1)
    }
}

@MainActor
enum ClefArtwork {
    // Use the actual glyph's ink bounds, including font fallback and overhang.
    // A fixed transparent image can then fit inside the gutter at every height.
    static let image: UIImage = {
        let text = NSAttributedString(string: "𝄞", attributes: [
            .font: UIFont.systemFont(ofSize: 240),
            .foregroundColor: UIColor(red: 0.13, green: 0.22, blue: 0.34, alpha: 1)
        ])
        let line = CTLineCreateWithAttributedString(text as CFAttributedString)
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds).integral
        guard !bounds.isNull, !bounds.isInfinite, !bounds.isEmpty else { return UIImage() }
        let size = CGSize(width: max(1, bounds.width + 8), height: max(1, bounds.height + 8))
        return UIGraphicsImageRenderer(size: size).image { renderer in
            let context = renderer.cgContext
            context.translateBy(x: 4 - bounds.minX, y: 4 + bounds.maxY)
            context.scaleBy(x: 1, y: -1)
            context.textPosition = .zero
            CTLineDraw(line, context)
        }
    }()
}

private struct StaffView: View {
    @ObservedObject var store: SongStore
    @ObservedObject var audio: PlinkaAudio
    let height: CGFloat
    @State private var editing: MusicNote?
    let noteHeight: CGFloat
    let short: Bool
    let compactPhone: Bool

    var body: some View {
        let metrics = StaffMetrics(height: height, short: short,
                                   steps: store.song.stepCount, compactPhone: compactPhone, noteHeight: noteHeight)
        FollowScrollView(audio: audio, metrics: metrics) {
            StaffContent(store: store, audio: audio, metrics: metrics, edit: { editing = $0 })
        }
        .sheet(item: $editing) { note in
            NoteSoundPanel(store: store, audio: audio, id: note.id)
        }
        .background(PlukiStyle.paper, in: RoundedRectangle(cornerRadius: 22))
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(.white.opacity(0.7), lineWidth: 1))
        .overlay(alignment: .topTrailing) {
            if store.erasing {
                Text("Eraser on").font(.caption.bold())
                    .padding(8)
                    .background(PlukiStyle.paper, in: Capsule())
                    .padding(6)
            }
        }
    }
}

private struct NoteSoundPanel: View {
    @ObservedObject var store: SongStore
    let audio: PlinkaAudio
    let id: UUID
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            if let note = store.song.notes.first(where: { $0.id == id }) {
                VStack(alignment: .leading, spacing: 13) {
                    HStack {
                        InstrumentSticker(instrument: note.instrument).frame(width: 56, height: 56)
                            .overlay {
                                if note.settings != NoteSound() {
                                    StickerMarks(sound: note.settings, row: 56)
                                }
                            }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(note.instrument.label).font(.title2.bold())
                            Text("Make your sound").font(.subheadline)
                        }
                        Spacer()
                        Button("Done") { dismiss() }.font(.headline).frame(minWidth: 44, minHeight: 44)
                    }
                    if note.instrument.canShapePitch {
                        choices("Big pitch change", labels: ["Low", "Normal", "High"],
                                selected: note.settings.octave.rawValue + 1) { index in
                            change(note) { $0.octave = SoundStep.allCases[index] }
                        } symbol: { index in
                            SoundMarkSymbol(mark: .range(SoundStep.allCases[index]))
                        }
                        choices("Small pitch change", labels: ["Lower", "Original", "Higher"],
                                selected: note.settings.fine.rawValue + 1) { index in
                            change(note) { $0.fine = SoundStep.allCases[index] }
                        } symbol: { index in
                            SoundMarkSymbol(mark: .fine(SoundStep.allCases[index]))
                        }
                    }
                    let lengths = note.instrument.soundLengths
                    choices("Sound length", labels: lengths.map { $0.rawValue.capitalized },
                            selected: lengths.firstIndex(of: note.settings.length) ?? 1) { index in
                        change(note) { $0.length = lengths[index] }
                    } symbol: { index in
                        SoundMarkSymbol(mark: .length(lengths[index]))
                    }
                    Button { store.useForPlacement(note.settings, instrument: note.instrument) } label: {
                        Label("Use for next notes", systemImage: store.placementSounds[note.instrument] == note.settings ? "checkmark.circle.fill" : "square.on.square")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    HStack {
                        Button("Reset sound") { change(note) { $0 = NoteSound() } }
                            .frame(minHeight: 44)
                        Spacer()
                        if store.placementSounds[note.instrument] != nil {
                            Button("Reset next notes") { store.useForPlacement(NoteSound(), instrument: note.instrument) }
                                .frame(minHeight: 44)
                        }
                    }.font(.subheadline.bold())
                }
                .padding(.horizontal, 20).padding(.vertical, 12)
                .frame(maxWidth: 480)
                .frame(maxWidth: .infinity)
            }
        }
        .fontDesign(.rounded).foregroundStyle(PlukiStyle.ink)
        .presentationDetents([.height(506), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(PlukiStyle.paper)
    }

    private func change(_ note: MusicNote, update: (inout NoteSound) -> Void) {
        var settings = note.settings
        update(&settings)
        store.editSound(id: id, settings: settings)
        var audition = note
        audition.sound = settings
        audio.preview(audition, tempo: store.song.tempo)
    }

    private func choices<Symbol: View>(_ title: String, labels: [String], selected: Int,
                                       action: @escaping (Int) -> Void,
                                       @ViewBuilder symbol: @escaping (Int) -> Symbol) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            HStack(spacing: 6) {
                ForEach(labels.indices, id: \.self) { index in
                    Button { action(index) } label: {
                        VStack(spacing: 2) {
                            symbol(index).frame(height: 24)
                            Text(labels[index]).font(.subheadline.bold())
                        }
                        .frame(maxWidth: .infinity, minHeight: 49)
                        .background(selected == index ? PlukiStyle.green.opacity(0.22) : .white.opacity(0.8),
                                    in: RoundedRectangle(cornerRadius: 13))
                        .overlay(alignment: .topTrailing) {
                            if selected == index {
                                Image(systemName: "checkmark").font(.caption2.bold()).padding(5)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(title + ", " + labels[index])
                    .accessibilityAddTraits(selected == index ? .isSelected : [])
                }
            }
        }
    }
}

private struct StaffMetrics: Equatable {
    let height: CGFloat
    let short: Bool
    let steps: Int
    let compactPhone: Bool
    var noteHeight: CGFloat? = nil
    var top: CGFloat { short ? 32 : 60 }
    var bottom: CGFloat { short ? 28 : 48 }
    var row: CGFloat { max(5, (height - top - bottom) / 8) }
    var cell: CGFloat { short ? 60 : 84 }
    var gutter: CGFloat { short ? 60 : (compactPhone ? 64 : 90) }
    var width: CGFloat { gutter + CGFloat(steps) * cell + 16 }
    var sticker: CGFloat {
        let originalRow = max(5, ((noteHeight ?? height) - top - bottom) / 8)
        return min(short ? 57.6 : 93.6, originalRow * (short ? 4.08 : 3.12))
    }
    func x(_ step: Double) -> CGFloat { gutter + (CGFloat(step) + 0.5) * cell }
}

private struct StaffContent: View {
    @ObservedObject var store: SongStore
    @ObservedObject var audio: PlinkaAudio
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let metrics: StaffMetrics
    let edit: (MusicNote) -> Void

    var body: some View {
        let neighbors = Dictionary(grouping: store.song.notes, by: \.step).values.reduce(into: [UUID: IndicatorSpacing]()) {
            $0.merge(IndicatorSpacing.column($1)) { first, _ in first }
        }
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(.clear).contentShape(Rectangle())
                .frame(width: metrics.width, height: metrics.height)
                .onTapGesture { location in
                    guard !audio.isPlaying, location.x >= metrics.gutter else { return }
                    let row = Int(((location.y - metrics.top) / metrics.row).rounded())
                    let step = Int(floor((location.x - metrics.gutter) / metrics.cell))
                    if let note = store.tap(step: step, row: row) { audio.preview(note, tempo: store.song.tempo) }
                }
            Image(uiImage: ClefArtwork.image).resizable().scaledToFit()
                .frame(width: metrics.gutter - 24, height: metrics.row * 7)
                .position(x: metrics.gutter * 0.5, y: metrics.top + metrics.row * 4)
                .allowsHitTesting(false)
            ForEach(0..<metrics.steps, id: \.self) { step in
                Text(step.isMultiple(of: 2) ? "\(step / 2 + 1)" : "·")
                    .font(.system(size: metrics.short ? 11 : 15, weight: .bold, design: .rounded))
                    .foregroundStyle(PlukiStyle.ink.opacity(0.4))
                    .position(x: metrics.x(Double(step)), y: 16)
                    .allowsHitTesting(false)
            }
            ForEach(store.song.notes) { note in
                let active = audio.isPlaying && !audio.isPaused && Int(audio.playheadStep ?? -1) == note.step
                PlayingSticker(instrument: note.instrument, active: active, reduceMotion: reduceMotion)
                    .frame(width: metrics.sticker, height: metrics.sticker)
                    .overlay {
                        if store.selectedID == note.id && !audio.isPlaying {
                            RoundedRectangle(cornerRadius: 12).strokeBorder(PlukiStyle.blue, lineWidth: 2).padding(-2)
                        }
                    }
                    // Limit hit targets to their beat cell even when artwork is larger.
                    .frame(width: max(44, metrics.cell - 4), height: max(44, metrics.sticker))
                    .contentShape(Rectangle())
                    .position(x: metrics.x(Double(note.step)), y: metrics.top + CGFloat(note.row) * metrics.row)
                    .gesture(LongPressGesture(minimumDuration: 0.48, maximumDistance: 10)
                        .exclusively(before: TapGesture())
                        .onEnded { value in
                            guard !audio.isPlaying else { return }
                            switch value {
                            case .first:
                                if note.instrument.canShapeSound && !store.erasing {
                                    store.selectedID = note.id
                                    edit(note)
                                }
                            case .second:
                                if store.erasing { store.remove(id: note.id) }
                                else { store.selectedID = note.id; audio.preview(note, tempo: store.song.tempo) }
                            }
                        })
                    .simultaneousGesture(DragGesture(minimumDistance: 12).onEnded { drag in
                        guard !audio.isPlaying else { return }
                        store.move(id: note.id,
                                   horizontal: Int((drag.translation.width / metrics.cell).rounded()),
                                   vertical: Int((drag.translation.height / metrics.row).rounded()))
                    })
                    .accessibilityElement(children: .ignore)
                    .accessibilityIdentifier("staff-note-" + String(note.step) + "-" + String(note.row))
                    .accessibilityActions {
                        if note.instrument.canShapeSound && !audio.isPlaying && !store.erasing {
                            Button("Make your sound") { edit(note) }
                        }
                    }
                    .accessibilityLabel("\(note.instrument.label), pitch position \(note.row + 1), step \(note.step + 1)")
            }
            // Draw marks after the complete chord so adjacent artwork cannot cover them.
            ForEach(store.song.notes.filter { $0.settings != NoteSound() }) { note in
                marks(for: note, spacing: neighbors[note.id] ?? IndicatorSpacing())
                    .frame(width: min(metrics.sticker, metrics.cell - 2), height: metrics.sticker)
                    .position(x: metrics.x(Double(note.step)), y: metrics.top + CGFloat(note.row) * metrics.row)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .frame(width: metrics.width, height: metrics.height)
    }

    @ViewBuilder
    private func marks(for note: MusicNote, spacing: IndicatorSpacing) -> some View {
        if !reduceMotion, audio.isPlaying, let interval = audio.soundIntervals[note.id], audio.beatOverlaps(interval) {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: audio.isPaused)) { _ in
                StickerMarks(sound: note.settings, row: metrics.row, spacing: spacing,
                             progress: interval.progress(at: audio.compositionSeconds()))
            }
        } else {
            StickerMarks(sound: note.settings, row: metrics.row, spacing: spacing)
        }
    }
}

/// The lines use a viewport-sized backing surface even for a 500-beat song.
/// Keeping this separate from the wide SwiftUI note content avoids oversized
/// Canvas textures and lets scrolling, rotation and returning Home redraw it.
@MainActor
private final class StaffGridView: UIView {
    private var metrics: StaffMetrics
    private var offset = CGPoint.zero

    init(metrics: StaffMetrics) {
        self.metrics = metrics
        super.init(frame: .zero)
        backgroundColor = .clear
        isOpaque = false
        isUserInteractionEnabled = false
        isAccessibilityElement = false
        contentMode = .redraw
        clipsToBounds = true
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func update(metrics: StaffMetrics, offset: CGPoint) {
        guard self.metrics != metrics || self.offset != offset else { return }
        self.metrics = metrics
        self.offset = offset
        setNeedsDisplay()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), bounds.width > 0 else { return }
        let ink = UIColor(PlukiStyle.ink)
        let left = max(0, metrics.gutter - 12 - offset.x)
        let right = min(bounds.width, metrics.width - offset.x)
        guard right > left else { return }
        context.setStrokeColor(ink.withAlphaComponent(0.85).cgColor)
        context.setLineWidth(1.35)
        for row in stride(from: 0, through: 8, by: 2) {
            let y = metrics.top + CGFloat(row) * metrics.row - offset.y
            context.move(to: CGPoint(x: left, y: y))
            context.addLine(to: CGPoint(x: right, y: y))
        }
        context.strokePath()
        // Include one column outside either edge for fractional scroll positions.
        let first = max(0, Int(floor((offset.x - metrics.gutter) / metrics.cell)) - 1)
        let last = min(metrics.steps - 1, Int(ceil((offset.x + bounds.width - metrics.gutter) / metrics.cell)) + 1)
        guard first <= last else { return }
        context.setLineWidth(1)
        context.setLineDash(phase: 0, lengths: [5, 6])
        for step in first...last {
            let x = metrics.x(Double(step)) - offset.x
            context.setStrokeColor(ink.withAlphaComponent(step.isMultiple(of: 2) ? 0.12 : 0.05).cgColor)
            context.move(to: CGPoint(x: x, y: 28 - offset.y))
            context.addLine(to: CGPoint(x: x, y: metrics.height - 15 - offset.y))
            context.strokePath()
        }
    }
}

/// The staff is hosted in a real scroll view. A display link moves only the
/// lightweight playhead and scroll offset; SwiftUI doesn't rebuild at 60 Hz.
private struct FollowScrollView<Content: View>: UIViewControllerRepresentable {
    let audio: PlinkaAudio
    let metrics: StaffMetrics
    @ViewBuilder let content: () -> Content

    func makeUIViewController(context: Context) -> FollowController<Content> {
        FollowController(audio: audio, metrics: metrics, content: content())
    }
    func updateUIViewController(_ controller: FollowController<Content>, context: Context) {
        controller.replaceMetrics(metrics)
        controller.host.rootView = content()
        controller.view.setNeedsLayout()
    }
    static func dismantleUIViewController(_ controller: FollowController<Content>, coordinator: ()) {
        controller.invalidate()
    }
}

@MainActor
private final class FrameTarget: NSObject {
    var callback: (() -> Void)?
    @objc func frame() { callback?() }
}

@MainActor
private final class FollowController<Content: View>: UIViewController, UIScrollViewDelegate {
    let audio: PlinkaAudio
    var metrics: StaffMetrics
    let host: UIHostingController<Content>
    private let scroll = UIScrollView()
    private let grid: StaffGridView
    private let playhead = UIView()
    private let marker = UIView()
    private let target = FrameTarget()
    private var link: CADisplayLink?
    private var wasPlaying = false

    init(audio: PlinkaAudio, metrics: StaffMetrics, content: Content) {
        self.audio = audio; self.metrics = metrics
        grid = StaffGridView(metrics: metrics)
        host = UIHostingController(rootView: content)
        super.init(nibName: nil, bundle: nil)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.addSubview(grid)
        scroll.delegate = self
        scroll.backgroundColor = .clear
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.showsHorizontalScrollIndicator = true
        scroll.alwaysBounceVertical = false
        scroll.isDirectionalLockEnabled = true
        scroll.delaysContentTouches = false
        view.addSubview(scroll)
        addChild(host)
        host.view.backgroundColor = .clear
        // This is a wide music canvas, not a screen-sized child safe area.
        host.safeAreaRegions = []
        scroll.addSubview(host.view)
        host.didMove(toParent: self)
        for item in [playhead, marker] {
            item.backgroundColor = UIColor(red: 0.13, green: 0.69, blue: 0.90, alpha: 1)
            item.isUserInteractionEnabled = false
            item.layer.cornerRadius = 2
            scroll.addSubview(item)
        }
        target.callback = { [weak self] in self?.advanceFrame() }
    }
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        grid.setNeedsDisplay()
        if link == nil {
            let display = CADisplayLink(target: target, selector: #selector(FrameTarget.frame))
            display.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            display.add(to: .main, forMode: .common)
            link = display
        }
    }
    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        invalidate()
    }
    func invalidate() { link?.invalidate(); link = nil }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        grid.frame = view.bounds
        scroll.frame = view.bounds
        host.view.frame = CGRect(x: 0, y: 0, width: metrics.width, height: metrics.height)
        scroll.contentSize = host.view.frame.size
        grid.update(metrics: metrics, offset: scroll.contentOffset)
        advanceFrame()
    }

    func replaceMetrics(_ new: StaffMetrics) {
        let old = metrics
        guard new != old else { return }
        let offset = scroll.contentOffset.x
        metrics = new
        guard offset > old.gutter, old.cell != new.cell, !audio.isPlaying else { return }
        let beat = (offset - old.gutter) / old.cell
        scroll.contentSize = CGSize(width: new.width, height: new.height)
        let x = min(new.gutter + beat * new.cell, max(0, new.width - scroll.bounds.width))
        scroll.setContentOffset(CGPoint(x: x, y: 0), animated: false)
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        grid.update(metrics: metrics, offset: scrollView.contentOffset)
    }

    private func advanceFrame() {
        let playing = audio.isPlaying
        scroll.isScrollEnabled = !playing || audio.isPaused
        playhead.isHidden = !playing
        marker.isHidden = !playing
        guard playing else {
            if wasPlaying { scroll.setContentOffset(.zero, animated: false) }
            wasPlaying = false
            return
        }
        wasPlaying = true
        guard let step = audio.currentPlaybackStep() else { return }
        let x = metrics.x(step)
        playhead.frame = CGRect(x: x - 1.5, y: 25, width: 3, height: max(1, metrics.height - 38))
        marker.frame = CGRect(x: x - 5, y: 22, width: 10, height: 8)
        guard !audio.isPaused else { return }
        // Continuous movement begins when the playhead reaches 38% of the
        // viewport. Clamp at both ends; a loop resets directly to its first beat.
        let desired = max(0, min(metrics.width - scroll.bounds.width, x - scroll.bounds.width * 0.38))
        scroll.setContentOffset(CGPoint(x: desired, y: 0), animated: false)
    }
}

#if DEBUG
/// Opt-in drawing regression: render short and long sheets at multiple scroll
/// positions using the actual grid view, including a hide/show and resize.
@MainActor
enum StaffGridSmokeCheck {
    static func runIfRequested() {
        guard ProcessInfo.processInfo.arguments.contains("--check-staff-grid") else { return }
        let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        var passed = true
        // Layout math guard for nine complete playable rows on compact phones.
        // Rendering and actual hit testing still require the device matrix.
        for metrics in [
            StaffMetrics(height: 142, short: true, steps: 32, compactPhone: false),
            StaffMetrics(height: 264, short: false, steps: 32, compactPhone: true),
            StaffMetrics(height: 600, short: false, steps: 32, compactPhone: false)
        ] {
            passed = passed && metrics.cell >= 44
            for pitch in 0...8 {
                let center = metrics.top + CGFloat(pitch) * metrics.row
                passed = passed && center - metrics.sticker / 2 >= 0
                passed = passed && center + metrics.sticker / 2 <= metrics.height
            }
        }
        for short in [false, true] {
            let size = short ? CGSize(width: 820, height: 240) : CGSize(width: 390, height: 600)
            let grid = StaffGridView(metrics: StaffMetrics(height: size.height, short: short, steps: 32, compactPhone: !short))
            grid.frame = CGRect(origin: .zero, size: CGSize(width: 200, height: 200))
            grid.isHidden = true
            grid.frame = CGRect(origin: .zero, size: size)
            grid.isHidden = false
            for steps in [32, 256, Song.maximumSteps] {
                let metrics = StaffMetrics(height: size.height, short: short, steps: steps, compactPhone: !short)
                for fraction: CGFloat in [0, 0.5, 1] {
                    let offset = max(0, metrics.width - size.width) * fraction
                    grid.update(metrics: metrics, offset: CGPoint(x: offset, y: 0))
                    grid.layer.displayIfNeeded()
                    let format = UIGraphicsImageRendererFormat()
                    format.scale = 1
                    let image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
                        grid.layer.render(in: renderer.cgContext)
                    }
                    // Missing-grid regression: every staff line must leave visible ink.
                    for row in stride(from: 0, through: 8, by: 2) {
                        let point = CGPoint(x: size.width / 2, y: metrics.top + CGFloat(row) * metrics.row)
                        passed = passed && pixelAlpha(image, at: point) > 100
                    }
                    // The dashed timing guide must also render away from staff lines.
                    let step = max(0, Int(ceil((offset + 10 - metrics.gutter) / metrics.cell)))
                    let point = CGPoint(x: metrics.x(Double(step)) - offset, y: 30)
                    passed = passed && pixelAlpha(image, at: point) > 2
                    if steps == Song.maximumSteps {
                        let name = "grid-\(short ? "landscape" : "portrait")-\(Int(fraction * 100)).png"
                        try? image.pngData()?.write(to: directory.appendingPathComponent(name))
                    }
                }
            }
        }
        let result = passed ? "PASS: grid visible for 32/256/1000 positions, start/middle/end, portrait/landscape, hide/show and resize" : "FAIL: missing grid pixels"
        try? result.write(to: directory.appendingPathComponent("grid-check.txt"), atomically: true, encoding: .utf8)
    }

    private static func pixelAlpha(_ image: UIImage, at point: CGPoint) -> UInt8 {
        guard let pixel = image.cgImage?.cropping(to: CGRect(x: floor(point.x), y: floor(point.y), width: 1, height: 1)) else { return 0 }
        var bytes = [UInt8](repeating: 0, count: 4)
        bytes.withUnsafeMutableBytes { buffer in
            let context = CGContext(data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8,
                                    bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(pixel, in: CGRect(x: 0, y: 0, width: 1, height: 1))
        }
        return bytes[3]
    }
}
#endif

#if DEBUG
// Only runs in a disposable simulator when explicitly launched by the visual workflow.
// Drive existing views through their normal state; do not maintain duplicate mock layouts.
extension ComposerView {
    @MainActor private func runVisualTourIfRequested() async {
        guard ProcessInfo.processInfo.arguments.contains("--visual-tour") else { return }
        let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        func pause(_ seconds: Double = 1.5) async throws {
            try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        }
        func capture(_ name: String, landscape: Bool) async throws {
            try await pause()
            guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                  scene.interfaceOrientation.isLandscape == landscape else {
                throw NSError(domain: "VisualTourOrientation", code: 1)
            }
            let request = folder.appendingPathComponent("visual-ready.txt")
            let ack = folder.appendingPathComponent("visual-ack.txt")
            try? FileManager.default.removeItem(at: ack)
            try name.write(to: request, atomically: true, encoding: .utf8)
            for _ in 0..<180 {
                if (try? String(contentsOf: ack, encoding: .utf8)) == name {
                    try? FileManager.default.removeItem(at: request)
                    return
                }
                try await pause(0.5)
            }
            throw NSError(domain: "VisualTourCaptureTimeout", code: 2)
        }
        do {
            try await pause(2)
            store.openSample(SampleSong.all.first { $0.song.title == "Pluki Pop" }!)
            _ = store.saveSong(named: "A very long song name for checking saved project rows and the Save keyboard")
            store.openSample(SampleSong.all.first { $0.song.title == "Ode to Joy" }!)
            _ = store.saveSong(named: "Ode to Joy")
            store.openSample(SampleSong.all.first { $0.song.title == "Pluki Pop" }!)
            for landscape in [false, true] {
                guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene else {
                    throw NSError(domain: "VisualTourScene", code: 3)
                }
                visualStage = landscape ? "rotate-landscape" : "rotate-portrait"
                // XCTest rotates the simulated hardware, including iPad multitasking scenes.
                for _ in 0..<120 {
                    if scene.interfaceOrientation.isLandscape == landscape { break }
                    try await pause(0.5)
                }
                try await pause(2)
                let prefix = landscape ? "landscape" : "portrait"
                showHome = true
                try await capture(prefix + "-01-home", landscape: landscape)
                showHome = false
                try await capture(prefix + "-02-composer", landscape: landscape)
                showSongMenu = true
                try await capture(prefix + "-03-menu", landscape: landscape)
                showSongMenu = false
                renameTitle = "A very long song name for checking the Rename keyboard"
                showRename = true
                try await capture(prefix + "-03b-rename-keyboard", landscape: landscape)
                showRename = false
                try await pause()
                showSongs = true
                try await capture(prefix + "-04-open", landscape: landscape)
                showSongs = false
                try await pause()
                saveTitle = "A very long song name for checking the Save keyboard"
                showSave = true
                try await capture(prefix + "-05-save-keyboard", landscape: landscape)
                showSave = false
                try await pause()
                showSamples = true
                try await capture(prefix + "-06-samples", landscape: landscape)
                showSamples = false
                try await pause()
                showSettings = true
                try await capture(prefix + "-07-settings", landscape: landscape)
                settingsPath = [.contact]
                try await capture(prefix + "-07b-contact", landscape: landscape)
                settingsPath = []
                showSettings = false
                try await pause()
                showVideoExport = true
                // The export screen prepares a short real preview in visual-tour mode.
                for _ in 0..<120 {
                    if FileManager.default.fileExists(atPath: folder.appendingPathComponent("visual-preview-ready.txt").path) { break }
                    try await pause(0.5)
                }
                guard FileManager.default.fileExists(atPath: folder.appendingPathComponent("visual-preview-ready.txt").path) else {
                    throw NSError(domain: "VisualTourPreviewTimeout", code: 4)
                }
                try await capture(prefix + "-08-video-preview", landscape: landscape)
                showVideoExport = false
                try await pause()
                try? FileManager.default.removeItem(at: folder.appendingPathComponent("visual-preview-ready.txt"))
            }
            visualStage = "finished"
            try "PASS: captured 20 screens; human visual review required.".write(to: folder.appendingPathComponent("visual-result.txt"), atomically: true, encoding: .utf8)
        } catch {
            visualStage = "failed"
            try? "FAIL: \(error)".write(to: folder.appendingPathComponent("visual-result.txt"), atomically: true, encoding: .utf8)
        }
    }
}
#endif
