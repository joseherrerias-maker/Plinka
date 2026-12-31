import SwiftUI

struct SongLibrary: View {
    enum Collection { case saved, samples }
    let collection: Collection
    @ObservedObject var store: SongStore
    @ObservedObject var audio: PlinkaAudio
    let newSong: () -> Void
    let openSaved: (SavedSong) -> Void
    let openSample: (SampleSong) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""
    @State private var pendingDelete: SavedSong?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var saved: Bool { collection == .saved }
    private var title: String { saved ? "My Songs" : "Sample Songs" }
    private var matches: [SavedSong] {
        search.isEmpty ? store.savedSongs : store.savedSongs.filter { $0.song.title.localizedStandardContains(search) }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                HStack(spacing: 2) {
                    PlukiMascot(dancing: audio.previewID != nil, beat: audio.playbackBeat)
                        .frame(width: 40, height: 48)
                    Text("pluki!").font(.system(.title2, design: .rounded, weight: .black)).tracking(-1)
                }.accessibilityLabel("Pluki")
                Spacer()
                Button("Done") { audio.stopLibraryPreview(); dismiss() }
                    .font(.headline).padding(.horizontal, 16).frame(minHeight: 44)
                    .studioSurface(radius: 22)
            }.padding(.bottom, 10)
            HStack(spacing: 9) {
                Image(systemName: saved ? "folder.fill" : "music.note.list")
                    .foregroundStyle(saved ? Color.orange : .purple)
                    .accessibilityHidden(true)
                Text(title).font(.system(.title2, design: .rounded, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                if saved {
                    Button(action: newSong) {
                        Label("New Song", systemImage: "plus").font(.subheadline.bold())
                            .padding(.horizontal, 11).frame(minHeight: 44)
                            .background(PlukiStyle.green, in: Capsule()).foregroundStyle(.white)
                    }
                }
            }.padding(.bottom, 10)
            if saved {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Search my songs", text: $search).accessibilityLabel("Search my songs")
                        .submitLabel(.search)
                    if !search.isEmpty {
                        Button { search = "" } label: { Image(systemName: "xmark.circle.fill").frame(width: 44,height: 44) }
                            .accessibilityLabel("Clear search")
                    }
                }.padding(.horizontal, 12).frame(minHeight: 44).studioSurface(radius: 15).padding(.bottom, 10)
            }
            ScrollView {
                LazyVStack(spacing: 1) {
                    if saved {
                        if matches.isEmpty {
                            ContentUnavailableView(store.savedSongs.isEmpty ? "No saved songs yet" : "No matching songs",
                                systemImage: "music.note.list",
                                description: Text(store.savedSongs.isEmpty ? "Choose Save song in the song menu to keep your melody." : "Try a different song name."))
                        }
                        ForEach(matches) { item in
                            row(id: item.id.uuidString, song: item.song, sticker: item.song.representativeInstrument,
                                subtitle: "\(item.song.notes.count) notes · \(Int(item.song.tempo)) BPM",
                                savedItem: item, open: { openSaved(item) })
                        }
                    } else {
                        let featured = SampleSong.all.filter { $0.challenge != nil }
                        if !featured.isEmpty {
                            sectionTitle("Musical challenges")
                            ForEach(featured) { sample in sampleRow(sample) }
                            sectionTitle("More songs")
                        }
                        ForEach(SampleSong.all.filter { $0.challenge == nil }) { sample in
                            sampleRow(sample)
                        }
                    }
                }.clipShape(RoundedRectangle(cornerRadius: 18))
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .padding(.horizontal, 14).padding(.top, 16).padding(.bottom, 6)
        .frame(maxWidth: 730).frame(maxWidth: .infinity)
        .background(PlukiStyle.mint.ignoresSafeArea()).foregroundStyle(PlukiStyle.ink)
        .buttonStyle(StudioPress())
        .alert("Delete saved song?", isPresented: Binding(get: { pendingDelete != nil },
               set: { if !$0 { pendingDelete = nil } }), presenting: pendingDelete) { item in
            Button("Delete", role: .destructive) {
                if audio.previewID == item.id.uuidString { audio.stopLibraryPreview() }
                store.deleteSavedSong(id: item.id)
            }
            Button("Cancel", role: .cancel) {}
        } message: { item in
            Text("Remove “\(item.song.title)” from saved songs? Your current melody will stay open.")
        }
        .onDisappear { audio.stopLibraryPreview() }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(.system(.headline, design: .rounded, weight: .bold))
            .padding(.horizontal, 14).padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlukiStyle.lavender)
            .accessibilityAddTraits(.isHeader)
    }

    private func sampleRow(_ sample: SampleSong) -> some View {
        row(id: sample.id, song: sample.song, sticker: sample.coverInstrument,
            subtitle: sample.detail, savedItem: nil, challenge: sample.challenge,
            open: { openSample(sample) })
    }

    private func row(id: String, song: Song, sticker: Instrument?, subtitle: String,
                     savedItem: SavedSong?, challenge: String? = nil, open: @escaping () -> Void) -> some View {
        HStack(spacing: 2) {
            Button {
                audio.stopLibraryPreview()
                open()
            } label: {
                HStack(spacing: 10) {
                    Group {
                        if let sticker {
                            Image(sticker.rawValue).resizable().scaledToFit().padding(6)
                        } else {
                            Image(systemName: "music.note").font(.title).foregroundStyle(PlukiStyle.green)
                        }
                    }
                    .frame(width: typeSize.isAccessibilitySize ? 38 : 50, height: typeSize.isAccessibilitySize ? 38 : 50)
                    .background((sticker?.tint ?? PlukiStyle.green).opacity(0.16), in: RoundedRectangle(cornerRadius: 13))
                    .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(song.title).font(.system(.headline, design: .rounded, weight: .bold))
                        Text(subtitle).font(.subheadline)
                        if let savedItem {
                            if savedItem.isRecovery == true {
                                Label("Recovered draft", systemImage: "arrow.uturn.backward.circle").font(.caption.bold())
                            }
                            Text(savedItem.savedAt, style: .date).font(.caption)
                        } else if let challenge {
                            MusicalChallengeHint(prompt: challenge)
                        } else {
                            Text("\((song.stepCount + 7) / 8) measures").font(.caption)
                        }
                    }.foregroundStyle(PlukiStyle.ink)
                    Spacer(minLength: 0)
                }
                .multilineTextAlignment(.leading).contentShape(Rectangle())
            }
            .accessibilityHint("Opens the song in the editor")
            .accessibilityIdentifier("open-song-" + id)
            let active = audio.previewID == id
            Button { audio.toggleLibraryPreview(id: id, song: song) } label: {
                Image(systemName: active ? "stop.fill" : "play.fill").font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white).frame(width: 32, height: 32)
                    .background(PlukiStyle.green, in: Circle()).frame(width: 44, height: 44)
            }
            .disabled(song.notes.isEmpty)
            .accessibilityLabel(active ? "Stop preview, \(song.title)" : "Preview \(song.title)")
            if let savedItem {
                Menu {
                    Button("Delete song", systemImage: "trash", role: .destructive) { pendingDelete = savedItem }
                } label: {
                    Image(systemName: "ellipsis").font(.headline).frame(width: 44, height: 44)
                }.accessibilityLabel("Manage \(song.title)")
            }
        }
        .padding(.leading, 10).padding(.trailing, 4).padding(.vertical, 9)
        .background(PlukiStyle.paper)
    }
}

struct MusicalChallengeHint: View {
    let prompt: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Image(systemName: "sparkles").foregroundStyle(PlukiStyle.blue).accessibilityHidden(true)
            (Text("Try this! ").bold() + Text(prompt))
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(.subheadline, design: .rounded))
        .foregroundStyle(PlukiStyle.ink)
        .multilineTextAlignment(.leading)
        .padding(.vertical, 5).padding(.horizontal, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlukiStyle.honey.opacity(0.65), in: RoundedRectangle(cornerRadius: 11))
    }
}
