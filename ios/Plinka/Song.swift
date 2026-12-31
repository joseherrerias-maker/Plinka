import SwiftUI
import Foundation

enum Instrument: String, Codable, CaseIterable, Identifiable {
    case piano, xylophone, guitar, trumpet, flute, bells, synth, drums
    case electricPiano = "electric-piano"
    case musicBox = "music-box"
    case electricGuitar = "electric-guitar"
    case bassGuitar = "bass-guitar"
    case violin
    case cello
    case ukulele
    case harp
    case saxophone
    case kick
    case snare
    case hiHat = "hi-hat"
    case tambourine
    case synthPad = "synth-pad"
    case puppy, kitten, chicken, pig, cow, frog, sparkle, boing, bubbles, whistle, laser, clap, pop, robot

    var id: String { rawValue }
    var label: String {
        switch self {
        case .electricPiano: return "Electric Piano"
        case .musicBox: return "Music Box"
        case .electricGuitar: return "Electric Guitar"
        case .bassGuitar: return "Bass Guitar"
        case .violin: return "Violin"
        case .cello: return "Cello"
        case .ukulele: return "Ukulele"
        case .harp: return "Harp"
        case .saxophone: return "Saxophone"
        case .kick: return "Kick"
        case .snare: return "Snare"
        case .hiHat: return "Hi-hat"
        case .tambourine: return "Tambourine"
        case .synthPad: return "Synth Pad"
        case .piano: return "Piano"
        case .xylophone: return "Xylophone"
        case .guitar: return "Guitar"
        case .trumpet: return "Trumpet"
        case .flute: return "Flute"
        case .bells: return "Bells"
        case .synth: return "Synth"
        case .drums: return "Drums"
        case .puppy: return "Puppy"
        case .kitten: return "Kitten"
        case .sparkle: return "Sparkle"
        case .boing: return "Boing"
        case .chicken: return "Chicken"
        case .pig: return "Pig"
        case .cow: return "Cow"
        case .frog: return "Frog"
        case .bubbles: return "Bubbles"
        case .whistle: return "Whistle"
        case .laser: return "Laser"
        case .clap: return "Clap"
        case .pop: return "Pop"
        case .robot: return "Robot"
        }
    }
    var emoji: String {
        switch self {
        case .electricPiano: return "🎹"
        case .musicBox: return "🎶"
        case .electricGuitar: return "🎸"
        case .bassGuitar: return "🎸"
        case .violin: return "🎻"
        case .cello: return "🎻"
        case .ukulele: return "🎸"
        case .harp: return "🎶"
        case .saxophone: return "🎷"
        case .kick: return "🥁"
        case .snare: return "🥁"
        case .hiHat: return "🥁"
        case .tambourine: return "🎶"
        case .synthPad: return "🎹"
        case .piano: return "🎹"
        case .xylophone: return "🎼"
        case .guitar: return "🎸"
        case .trumpet: return "🎺"
        case .flute: return "🪈"
        case .bells: return "🔔"
        case .synth: return "⚡️"
        case .drums: return "🥁"
        case .puppy: return "🐶"
        case .kitten: return "🐱"
        case .sparkle: return "⭐️"
        case .boing: return "🌈"
        case .chicken: return "🐔"
        case .pig: return "🐷"
        case .cow: return "🐮"
        case .frog: return "🐸"
        case .bubbles: return "🫧"
        case .whistle: return "🎵"
        case .laser: return "🚀"
        case .clap: return "👏"
        case .pop: return "💥"
        case .robot: return "🤖"
        }
    }
    var tint: Color {
        switch self {
        case .electricPiano: return Color.mint
        case .musicBox: return Color.orange
        case .electricGuitar: return Color.red
        case .bassGuitar: return Color.teal
        case .violin: return Color.orange
        case .cello: return Color.brown
        case .ukulele: return Color.yellow
        case .harp: return Color.orange
        case .saxophone: return Color.yellow
        case .kick: return Color.teal
        case .snare: return Color.red
        case .hiHat: return Color.yellow
        case .tambourine: return Color.orange
        case .synthPad: return Color.blue
        case .piano: return Color(red: 0.59, green: 0.49, blue: 0.88)
        case .xylophone: return Color(red: 1.00, green: 0.78, blue: 0.36)
        case .guitar: return Color(red: 1.00, green: 0.60, blue: 0.50)
        case .trumpet: return Color(red: 1.00, green: 0.72, blue: 0.38)
        case .flute: return Color(red: 0.43, green: 0.82, blue: 0.80)
        case .bells: return Color(red: 1.00, green: 0.83, blue: 0.54)
        case .synth: return Color(red: 0.54, green: 0.76, blue: 1.00)
        case .puppy: return Color.orange
        case .kitten: return Color.purple
        case .sparkle: return Color.yellow
        case .boing: return Color.pink
        case .drums: return Color(red: 0.77, green: 0.60, blue: 0.93)
        case .chicken: return Color.orange
        case .pig: return Color.pink
        case .cow: return Color.brown
        case .frog: return Color.green
        case .bubbles: return Color.cyan
        case .whistle: return Color.mint
        case .laser: return Color.blue
        case .clap: return Color.orange
        case .pop: return Color.pink
        case .robot: return Color.teal
        }
    }
}

extension Instrument {
    static let trayRoots: [Instrument] = [.piano, .xylophone, .guitar, .trumpet, .flute, .bells, .synth, .drums]
    static let musicalInstruments = trayRoots.flatMap { $0.variants }

    var variants: [Instrument] {
        switch self {
        case .piano: return [.piano, .electricPiano, .musicBox]
        case .guitar: return [.guitar, .electricGuitar, .bassGuitar, .ukulele, .violin, .cello, .harp]
        case .trumpet: return [.trumpet, .saxophone]
        case .synth: return [.synth, .synthPad]
        case .drums: return [.drums, .kick, .snare, .hiHat, .tambourine]
        default: return [self]
        }
    }
}

enum SoundStep: Int, Codable, CaseIterable {
    case down = -1, center = 0, up = 1
}

enum SoundLength: String, Codable, CaseIterable {
    case short, normal, long
    func gate(at tempo: Double) -> Double? {
        switch self {
        case .normal: return nil
        case .short: return 30 / tempo
        case .long: return 120 / tempo
        }
    }
}

struct NoteSound: Codable, Equatable {
    var octave: SoundStep = .center
    var fine: SoundStep = .center
    var length: SoundLength = .normal

    var semitones: Int { 12 * octave.rawValue + fine.rawValue }
}

extension Instrument {
    static let animals: [Instrument] = [.puppy, .kitten, .chicken, .pig, .cow, .frog]
    static let fun: [Instrument] = [.sparkle, .boing, .bubbles, .whistle, .laser, .clap, .pop, .robot]

    var canShapeSound: Bool { canShapePitch || Self.animals.contains(self) }
    var canShapePitch: Bool {
        self == .robot || Instrument.musicalInstruments.contains(self) && !Instrument.drums.variants.contains(self)
    }
    var soundLengths: [SoundLength] {
        // These recordings contain a short, complete call with very little tail.
        self == .puppy || self == .frog ? [.short, .normal] : SoundLength.allCases
    }

    func supports(_ sound: NoteSound) -> Bool {
        canShapeSound && soundLengths.contains(sound.length)
            && (canShapePitch || (sound.octave == .center && sound.fine == .center))
    }

    var holdsTone: Bool {
        [.violin, .cello, .flute, .trumpet, .saxophone, .synthPad, .synth].contains(self)
    }
}

struct MusicNote: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var step: Int
    var row: Int
    var instrument: Instrument
    // Absent on legacy notes. Reset removes the extension from the saved note.
    var sound: NoteSound? = nil
    var settings: NoteSound { sound ?? NoteSound() }
}

struct Song: Codable, Equatable {
    var title: String = "My First Song"
    var tempo: Double = 110
    var loop: Bool = false
    var notes: [MusicNote] = []
    // Optional for backward-compatible decoding of existing drafts and saved songs.
    var sheetSteps: Int? = nil
    // Each numbered beat contains two note positions (the number and the dot).
    static let automaticSheetLimit = 500 * 2
    static let maximumSteps = automaticSheetLimit
    var stepCount: Int { max(32, min(Self.maximumSteps, sheetSteps ?? 32)) }

    // Derived from the song, so older saves and recovered drafts need no migration.
    var representativeInstrument: Instrument? {
        var counts: [Instrument: (count: Int, first: Int)] = [:]
        for note in notes {
            let previous = counts[note.instrument] ?? (0, note.step)
            counts[note.instrument] = (previous.count + 1, min(previous.first, note.step))
        }
        return counts.min { a, b in
            if a.value.count != b.value.count { return a.value.count > b.value.count }
            if a.value.first != b.value.first { return a.value.first < b.value.first }
            return a.key.rawValue < b.key.rawValue
        }?.key
    }
}

// Pluki arrangements of traditional/classical themes and original compositions.
// Times are half-beat steps; all pitches fit the existing nine-row staff.
// Versioned interchange format. It contains notes only, never executable or remote content.
struct PlukiSongFile: Codable {
    let format: String
    let version: Int
    let song: Song
    static let maximumBytes = 1_048_576

    enum ImportError: LocalizedError {
        case invalid(String)
        var errorDescription: String? {
            if case .invalid(let message) = self { return message }
            return nil
        }
    }

    static func decode(_ data: Data) throws -> Song {
        guard data.count <= maximumBytes else {
            throw ImportError.invalid("This song file is too large. The limit is 1 MB.")
        }
        let file: PlukiSongFile
        do { file = try JSONDecoder().decode(Self.self, from: data) }
        catch { throw ImportError.invalid("This is not a valid Pluki song file.") }
        guard file.format == "pluki-song", (1...2).contains(file.version) else {
            throw ImportError.invalid("This song file uses an unsupported format or version.")
        }
        guard file.version == 2 || !file.song.notes.contains(where: { $0.sound != nil }) else {
            throw ImportError.invalid("Expressive notes need a version 2 project.")
        }
        return try validated(file.song)
    }

    // Keep simple projects readable by version-1 apps.
    // Older songs can use an automatic sheet length; normalize a copy only.
    static func encode(_ source: Song) throws -> Data {
        var song = source
        if song.sheetSteps == nil { song.sheetSteps = song.stepCount }
        let validatedSong = try validated(song)
        let wrapper = Self(format: "pluki-song", version: song.notes.contains { $0.sound != nil } ? 2 : 1, song: validatedSong)
        let bytes = try JSONEncoder().encode(wrapper)
        guard bytes.count <= maximumBytes else {
            throw ImportError.invalid("This project is too large to export. The limit is 1 MB.")
        }
        return bytes
    }

    static func validated(_ source: Song) throws -> Song {
        var song = source
        song.title = song.title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !song.title.isEmpty, song.title.count <= 80,
              !song.title.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            throw ImportError.invalid("The song needs a title of 1–80 characters without line breaks.")
        }
        guard song.sheetSteps != nil, !song.notes.isEmpty else {
            throw ImportError.invalid("The song has an invalid sheet length or note count.")
        }
        try validateStructure(song)
        return song
    }

    // Stored drafts may be empty and may predate explicit sheet lengths.
    static func validateStructure(_ song: Song) throws {
        guard song.tempo.isFinite, (65...160).contains(song.tempo) else {
            throw ImportError.invalid("The song tempo must be between 65 and 160 BPM.")
        }
        let length = song.sheetSteps ?? 32
        guard (32...Song.maximumSteps).contains(length), song.notes.count <= length * 9 else {
            throw ImportError.invalid("The song has an invalid sheet length or note count.")
        }
        var cells = Set<String>()
        var ids = Set<UUID>()
        for note in song.notes {
            guard note.sound == nil || note.instrument.supports(note.settings) else {
                throw ImportError.invalid("These sound settings are unavailable for this sticker.")
            }
            guard (0..<length).contains(note.step), (0..<9).contains(note.row),
                  cells.insert("\(note.step):\(note.row)").inserted,
                  ids.insert(note.id).inserted else {
                throw ImportError.invalid("The song contains out-of-range or overlapping notes.")
            }
        }
    }
}

struct SampleSong: Identifiable {
    let id: String
    let detail: String
    let song: Song

    var challenge: String? {
        switch id {
        case "pluki-space-adventure":
            return "Find the first three robot stickers. Move the third one higher. What does the robot say now?"
        case "swan-lake":
            return "Move the first high piano sticker down one line. How does the swan sound now?"
        case "turkish-march":
            return "Clap along at 120 BPM. Can you keep the beat when you go back to 160?"
        case "clair-de-lune":
            return "Find a quiet gap. Add one bell and listen for your little star."
        case "flight-of-the-bumblebee":
            return "Can you spot the first xylophone sticker before you hear it?"
        case "moonlight-sonata":
            return "Count piano notes in threes. Tap your knee on the first note of each group."
        default: return nil
        }
    }

    var coverInstrument: Instrument? {
        switch id {
        case "pluki-space-adventure": return .robot
        case "flight-of-the-bumblebee": return .xylophone
        case "pluki-theme", "ode-to-joy": return .piano
        case "frere-jacques", "mary-had-a-little-lamb": return .flute
        case "frog-hop": return .frog
        case "sleepy-moon": return .musicBox
        case "animal-parade": return .puppy
        case "twinkle", "jingle-bells": return .bells
        case "old-macdonald": return .cow
        case "pluki-pop": return .synth
        default: return song.representativeInstrument
        }
    }

    private static func phrase(_ pitches: [Int], durations: [Int],
                               instrument: Instrument, start: Int = 0) -> [MusicNote] {
        let staff = [77, 76, 74, 72, 71, 69, 67, 65, 64]
        precondition(pitches.count == durations.count && durations.allSatisfy { $0 > 0 })
        var step = start
        return zip(pitches, durations).map { pitch, duration in
            defer { step += duration }
            guard let row = staff.firstIndex(of: pitch) else { preconditionFailure("Sample pitch outside staff") }
            return MusicNote(step: step, row: row, instrument: instrument)
        }
    }

    // Keep each staff cell editable individually; melody takes precedence over decoration.
    private static func decorate(_ melody: [MusicNote], with accents: [MusicNote]) -> [MusicNote] {
        var occupied = Set(melody.map { "\($0.step):\($0.row)" })
        return melody + accents.filter { occupied.insert("\($0.step):\($0.row)").inserted }
    }

    // Playful original three-phrase signature melody: C-major, close-spaced notes,
    // a little rhythmic syncopation, and a clear, happy C5 resolution.
    // Each phrase occupies exactly 16 half-beat steps; the home loop spans 48.
    static var plukiTheme: SampleSong {
        let phrases: [[Int]] = [
            [72, 76, 77, 76, 72, 74, 76, 72, 69, 72],
            [74, 76, 77, 76, 74, 72, 74, 76, 72, 74],
            [76, 77, 76, 74, 72, 76, 74, 71, 69, 72]
        ]
        let rhythms: [[Int]] = [
            [2, 1, 1, 2, 2, 1, 1, 2, 2, 2],
            [1, 1, 2, 2, 1, 1, 2, 2, 2, 2],
            [2, 1, 1, 2, 1, 1, 2, 2, 2, 2]
        ]
        let melody = zip(phrases, rhythms).enumerated().flatMap { index, phraseData in
            phrase(phraseData.0, durations: phraseData.1, instrument: .piano,
                   start: index * 16)
        }
        // An editable staff arrangement of the home theme's piano hook and accompaniment.
        let accents = [
            MusicNote(step: 0, row: 8, instrument: .harp),
            MusicNote(step: 5, row: 6, instrument: .ukulele),
            MusicNote(step: 8, row: 7, instrument: .cello),
            MusicNote(step: 13, row: 5, instrument: .harp),
            MusicNote(step: 18, row: 8, instrument: .ukulele),
            MusicNote(step: 21, row: 5, instrument: .harp),
            MusicNote(step: 24, row: 6, instrument: .cello),
            MusicNote(step: 29, row: 6, instrument: .harp),
            MusicNote(step: 34, row: 8, instrument: .ukulele),
            MusicNote(step: 37, row: 6, instrument: .harp),
            MusicNote(step: 42, row: 6, instrument: .ukulele),
            MusicNote(step: 46, row: 8, instrument: .harp)
        ]
        let song = Song(title: "Pluki Theme", tempo: 132,
                        notes: decorate(melody, with: accents), sheetSteps: 48)
        return SampleSong(id: "pluki-theme",
                          detail: "Original · piano melody with harp, cello and ukulele", song: song)
    }

    private static var twinkle: Song {
        let a = [67,67,74,74,76,76,74,72,72,71,71,69,69,67]
        let b = [74,74,72,72,71,71,69,74,74,72,72,71,71,69]
        let rhythm = [2,2,2,2,2,2,4,2,2,2,2,2,2,4]
        let notes = phrase(a, durations: rhythm, instrument: .piano)
            + phrase(b, durations: rhythm, instrument: .bells, start: 32)
            + phrase(a, durations: rhythm, instrument: .piano, start: 64)
        let accents = phrase(Array(repeating: 64, count: 6), durations: Array(repeating: 16, count: 6), instrument: .guitar)
        return Song(title: "Twinkle, Twinkle, Little Star", tempo: 100,
                    notes: decorate(notes, with: accents), sheetSteps: 96)
    }

    private static var frereJacques: Song {
        // The low dominant in the final phrase is raised an octave to fit the staff.
        let pitches = [67,69,71,67,67,69,71,67,71,72,74,71,72,74,
                       74,76,74,72,71,67,74,76,74,72,71,67,67,74,67,67,74,67]
        let rhythm = [2,2,2,2,2,2,2,2,2,2,4,2,2,4,
                      1,1,1,1,2,2,1,1,1,1,2,2,2,2,4,2,2,4]
        let notes = phrase(pitches, durations: rhythm, instrument: .flute)
            + phrase(pitches, durations: rhythm, instrument: .xylophone, start: 64)
        let bells = [0,32,64,96].map { MusicNote(step: $0, row: 8, instrument: .bells) }
        return Song(title: "Frère Jacques", tempo: 108,
                    notes: decorate(notes, with: bells), sheetSteps: 128)
    }

    private static var odeToJoy: Song {
        let opening = [71,71,72,74,74,72,71,69,67,67,69,71,71,69,69]
        let answer = [71,71,72,74,74,72,71,69,67,67,69,71,69,67,67]
        let rhythm = [2,2,2,2,2,2,2,2,2,2,2,2,3,1,4]
        let notes = phrase(opening, durations: rhythm, instrument: .piano)
            + phrase(answer, durations: rhythm, instrument: .piano, start: 32)
            + phrase(opening, durations: rhythm, instrument: .flute, start: 64)
            + phrase(answer, durations: rhythm, instrument: .piano, start: 96)
        let accents = [64,80,96,112].map { MusicNote(step: $0, row: 8, instrument: .bells) }
        return Song(title: "Ode to Joy", tempo: 112,
                    notes: decorate(notes, with: accents), sheetSteps: 128)
    }

    private static var oldMacDonald: Song {
        let refrain = [72,72,72,67,69,69,67,76,76,74,74,72]
        let rhythm = [2,2,2,2,2,2,4,2,2,2,2,8]
        var notes: [MusicNote] = []
        for (verse, animal) in [Instrument.cow, .chicken].enumerated() {
            let start = verse * 96
            notes += phrase(refrain, durations: rhythm, instrument: .xylophone, start: start)
            // A spacious call-and-response break between the familiar refrains.
            notes += phrase([67,69,72,69,67,72,74,72],
                            durations: [2,2,4,2,2,4,8,8], instrument: .guitar, start: start + 32)
            notes += [38,46,52,56,60].map { MusicNote(step: start + $0, row: 5, instrument: animal) }
            notes += phrase(refrain, durations: rhythm, instrument: .xylophone, start: start + 64)
        }
        return Song(title: "Old MacDonald", tempo: 110, notes: notes, sheetSteps: 192)
    }

    private static var plukiPop: Song {
        let a = [72,76,74,72,71,67,69,76,74,71,72,69,67,69,71,72]
        let b = [76,74,72,69,72,74,71,67,69,71,74,76,74,72,71,67]
        let rhythm = [2,1,3,2,2,1,3,2,2,1,3,2,2,1,3,2]
        var notes: [MusicNote] = []
        for section in 0..<4 {
            let start = section * 32
            notes += phrase(section == 1 ? b : a, durations: rhythm,
                            instrument: section == 2 ? .xylophone : .synth, start: start)
        }
        let drums = stride(from: 0, to: 120, by: 4).map { MusicNote(step: $0, row: 8, instrument: .drums) }
        return Song(title: "Pluki Pop", tempo: 124,
                    notes: decorate(notes, with: drums), sheetSteps: 128)
    }

    private static var animalParade: Song {
        let calls = [[67,71,74,72,69,72,71,67,69,74,72,71],
                     [72,74,76,74,72,69,71,74,72,69,71,67]]
        let rhythm = [2,1,5,2,1,5,2,1,5,2,1,5]
        let animals: [Instrument] = [.puppy, .frog, .chicken, .pig, .cow, .kitten]
        var notes: [MusicNote] = []
        for section in 0..<4 {
            let start = section * 32
            notes += phrase(calls[section % 2], durations: rhythm, instrument: .xylophone, start: start)
            for (index, offset) in [5,13,21,29].enumerated() {
                notes.append(MusicNote(step: start + offset, row: 5,
                                       instrument: animals[(section * 4 + index) % animals.count]))
            }
        }
        notes += phrase([72,71,69,67], durations: [4,4,4,4], instrument: .bells, start: 128)
        return Song(title: "Animal Parade", tempo: 104, notes: notes, sheetSteps: 144)
    }

    static let all = catalog(in: Bundle.main.resourceURL)

    static func catalog(in resources: URL?) -> [SampleSong] {
        func projects(_ entries: [(String, String)]) -> [SampleSong] {
            entries.compactMap { id, detail in
                guard let url = resources?.appendingPathComponent("Showcase").appendingPathComponent(id + ".pluki"),
                      let data = try? Data(contentsOf: url),
                      let song = try? PlukiSongFile.decode(data) else { return nil }
                return SampleSong(id: id, detail: detail, song: song)
            }
        }

        let discoveries = projects([
            ("pluki-space-adventure", "Pluki · A robot answers in space"),
            ("swan-lake", "Tchaikovsky · A swan on the water"),
            ("turkish-march", "Mozart · A speedy piano march"),
            ("clair-de-lune", "Debussy · A moonlit piano"),
            ("flight-of-the-bumblebee", "Rimsky-Korsakov · A buzzing chase"),
            ("moonlight-sonata", "Beethoven · A rocking rhythm")
        ])
        let additions = projects([
            ("frog-hop", "Original · A frog answers the xylophone"),
            ("jingle-bells", "Pierpont · Piano, bells and xylophone"),
            ("mary-had-a-little-lamb", "Traditional · Flute, piano and harp"),
            ("sleepy-moon", "Original · Music box lullaby with harp")
        ])
        let showcase = projects([
            ("plukis-little-orchestra", "Original · Strings and harp"),
            ("pluki-rocks", "Original · Electric guitar band"),
            ("rainbow-dance", "Original · Synth and claps"),
            ("chicken-groove", "Original · Farmyard rhythms"),
            ("robot-party", "Original · Robot melody"),
            ("fur-elise", "Beethoven · Piano opening theme"),
            ("sidewalk-stereo", "Original · Electric piano and guitar")
        ])
        return [
            plukiTheme,
            SampleSong(id: "frere-jacques", detail: "Traditional · flute and xylophone verses", song: frereJacques),
        ] + additions + [
            SampleSong(id: "ode-to-joy", detail: "Beethoven theme · piano and flute variation", song: odeToJoy),
            SampleSong(id: "animal-parade", detail: "Original · six animal friends and a bell finale", song: animalParade),
            SampleSong(id: "twinkle", detail: "Traditional · complete melody with piano and bells", song: twinkle),
            SampleSong(id: "old-macdonald", detail: "Traditional theme · cow and chicken replies", song: oldMacDonald),
            SampleSong(id: "pluki-pop", detail: "Original · synth melody, contrast and return", song: plukiPop)
        ] + showcase + discoveries
    }
}

struct SavedSong: Codable, Identifiable {
    var id: UUID = UUID()
    var song: Song
    var savedAt: Date = Date()
    // Optional so pre-Build-29 libraries decode without a migration.
    var isRecovery: Bool? = nil
}

@MainActor
final class SongStore: ObservableObject {
    static let steps = 32
    static let pitches = [77, 76, 74, 72, 71, 69, 67, 65, 64] // F5 to E4
    private static let saveKey = "plinka-native-song-v1"

    @Published var song: Song {
        didSet { persist() }
    }
    @Published private(set) var sessionID = UUID() {
        didSet { placementSounds.removeAll() }
    }
    @Published private(set) var placementSounds: [Instrument: NoteSound] = [:]

    func useForPlacement(_ settings: NoteSound, instrument: Instrument) {
        guard instrument.supports(settings) else { return }
        placementSounds[instrument] = settings == NoteSound() ? nil : settings
    }

    func editSound(id: UUID, settings: NoteSound) {
        guard let index = song.notes.firstIndex(where: { $0.id == id }),
              song.notes[index].instrument.supports(settings), song.notes[index].settings != settings else { return }
        remember()
        song.notes[index].sound = settings == NoteSound() ? nil : settings
    }
    @Published private(set) var hasDraft = false
    @Published private(set) var savedSongs: [SavedSong] = []
    @Published var libraryError: String?
    private var activeSavedID: UUID?
    private var libraryReadable = true
    private static let libraryKey = "pluki-saved-songs-v1"
    private static let sampleBaselineKey = "pluki-sample-baseline-v1"
    private var sampleBaseline: Song?

    // Use the original draft even after edits. A saved song with the same
    // title must never acquire a challenge just because the name matches.
    func sampleChallenge(in catalog: [SampleSong]) -> String? {
        guard let sampleBaseline else { return nil }
        return catalog.first { $0.song == sampleBaseline }?.challenge
    }

    // Having touched New before does not mean there is music to continue.
    var hasMeaningfulDraft: Bool { hasDraft && !song.notes.isEmpty }

    var hasUnsavedChanges: Bool {
        if let saved = savedSongs.first(where: { $0.id == activeSavedID }) {
            return saved.song != song
        }
        if let sampleBaseline { return song != sampleBaseline }
        return song != Song()
    }

    private var needsRecovery: Bool { hasUnsavedChanges && !song.notes.isEmpty }

    private func updateSampleBaseline(_ sample: Song?) {
        sampleBaseline = sample
        if let sample, let data = try? JSONEncoder().encode(sample) {
            defaults.set(data, forKey: Self.sampleBaselineKey)
        } else {
            defaults.removeObject(forKey: Self.sampleBaselineKey)
        }
    }

    // All navigation that replaces the editor goes through this guard.
    // Preserve the exact composition (including UUIDs, tempo, loop and title)
    // without changing the working song or overwriting an existing saved item.
    @discardableResult
    private func preserveBeforeReplacing() -> Bool {
        guard needsRecovery else { return true }
        guard libraryReadable else {
            libraryError = "Could not protect your unfinished song because saved songs could not be read. Your song is still open."
            return false
        }
        if savedSongs.contains(where: { $0.isRecovery == true && $0.song == song }) {
            return true // This unchanged state already has a recoverable copy.
        }
        var entries = savedSongs
        entries.append(SavedSong(song: song, isRecovery: true))
        do {
            let bytes = try JSONEncoder().encode(entries)
            defaults.set(bytes, forKey: Self.libraryKey)
            guard defaults.data(forKey: Self.libraryKey) == bytes else {
                libraryError = "Could not save a recovery copy. Your unfinished song is still open."
                return false
            }
            savedSongs = entries.sorted { $0.savedAt > $1.savedAt }
            return true
        } catch {
            libraryError = "Could not save a recovery copy. Your unfinished song is still open."
            return false
        }
    }

    @discardableResult
    func saveSong(named name: String) -> Bool {
        guard libraryReadable else { libraryError = "Saved songs could not be read. Saving is paused to protect them."; return false }
        var snapshot = song
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        snapshot.title = title.isEmpty ? "Untitled Song" : String(title.prefix(80))
        var entries = savedSongs
        let id: UUID
        if let index = entries.firstIndex(where: { $0.id == activeSavedID && $0.song.title == snapshot.title }) {
            id = entries[index].id
            entries[index].song = snapshot
            entries[index].savedAt = Date()
        } else {
            let entry = SavedSong(song: snapshot)
            id = entry.id
            entries.append(entry)
        }
        do {
            let data = try JSONEncoder().encode(entries)
            defaults.set(data, forKey: Self.libraryKey)
            guard defaults.data(forKey: Self.libraryKey) == data else {
                libraryError = "Your song could not be saved. Please try again."
                return false
            }
            savedSongs = entries.sorted { $0.savedAt > $1.savedAt }
            activeSavedID = id
            updateSampleBaseline(nil)
            defaults.set(id.uuidString, forKey: "pluki-active-saved-song")
            song = snapshot
            if !snapshot.notes.isEmpty { defaults.set(true, forKey: "review.savedMusic") }
            return true
        } catch {
            libraryError = "Your song could not be saved. Please try again."
            return false
        }
    }

    /// Commit the new library only after validation and encoding both succeed.
    /// Existing saved entries are never replaced by an import, even with the same title.
    @discardableResult
    func importSong(_ incoming: Song) -> Bool {
        guard libraryReadable else {
            libraryError = "Saved songs could not be read. Import is paused to protect them."
            return false
        }
        do {
            let imported = try PlukiSongFile.validated(incoming)
            var entries = savedSongs
            if needsRecovery && !entries.contains(where: { $0.isRecovery == true && $0.song == song }) {
                entries.append(SavedSong(song: song, isRecovery: true))
            }
            let entry = SavedSong(song: imported)
            entries.append(entry)
            let data = try JSONEncoder().encode(entries)
            defaults.set(data, forKey: Self.libraryKey)
            guard defaults.data(forKey: Self.libraryKey) == data else {
                libraryError = "Import could not be saved. Your song is still open."
                return false
            }
            savedSongs = entries.sorted { $0.savedAt > $1.savedAt }
            // The old draft was saved in the same verified transaction.
            replaceWithSavedSong(entry)
            return true
        } catch {
            libraryError = error.localizedDescription
            return false
        }
    }

    @discardableResult
    func deleteSavedSong(id: UUID) -> Bool {
        guard libraryReadable else {
            libraryError = "Saved songs could not be read. Deletion is paused to protect them."
            return false
        }
        guard savedSongs.contains(where: { $0.id == id }) else { return true }
        let remaining = savedSongs.filter { $0.id != id }
        do {
            let data = try JSONEncoder().encode(remaining)
            defaults.set(data, forKey: Self.libraryKey)
            guard defaults.data(forKey: Self.libraryKey) == data else {
                libraryError = "This saved song could not be deleted. Please try again."
                return false
            }
            savedSongs = remaining
            if activeSavedID == id {
                activeSavedID = nil
                defaults.removeObject(forKey: "pluki-active-saved-song")
            }
            // Keep the working melody and its autosave intact.
            return true
        } catch {
            libraryError = "This saved song could not be deleted. Please try again."
            return false
        }
    }

    private func replaceWithSavedSong(_ saved: SavedSong) {
        sessionID = UUID()
        activeSavedID = saved.id
        updateSampleBaseline(nil)
        defaults.set(saved.id.uuidString, forKey: "pluki-active-saved-song")
        song = saved.song
        selectedID = nil
        erasing = false
        undoHistory.removeAll()
        redoHistory.removeAll()
    }

    @discardableResult
    func openSong(_ saved: SavedSong) -> Bool {
        guard preserveBeforeReplacing() else { return false }
        replaceWithSavedSong(saved)
        return true
    }

    @discardableResult
    func newSong() -> Bool {
        guard preserveBeforeReplacing() else { return false }
        sessionID = UUID()
        activeSavedID = nil
        updateSampleBaseline(nil)
        defaults.removeObject(forKey: "pluki-active-saved-song")
        song = Song()
        chosen = .piano
        selectedID = nil
        erasing = false
        undoHistory.removeAll()
        redoHistory.removeAll()
        return true
    }

    @discardableResult
    func openSample(_ sample: SampleSong) -> Bool {
        guard preserveBeforeReplacing() else { return false }
        sessionID = UUID()
        activeSavedID = nil
        defaults.removeObject(forKey: "pluki-active-saved-song")
        updateSampleBaseline(sample.song)
        song = sample.song
        selectedID = nil
        erasing = false
        undoHistory.removeAll()
        redoHistory.removeAll()
        return true
    }

    @Published var chosen: Instrument = .piano
    @Published var erasing = false
    @Published var selectedID: UUID?
    private var undoHistory: [Song] = []
    private var redoHistory: [Song] = []

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        self.song = Song()
        if let raw = defaults.object(forKey: Self.saveKey) {
            do {
                guard let data = raw as? Data else { throw CocoaError(.fileReadCorruptFile) }
                let draft = try JSONDecoder().decode(Song.self, from: data)
                try PlukiSongFile.validateStructure(draft)
                self._song = Published(initialValue: draft)
                self.hasDraft = true
            } catch {
                unreadableDraft = raw
                libraryError = "Pluki could not open the last draft. Its original data is protected on this device."
            }
        }
        if let raw = defaults.object(forKey: Self.libraryKey) {
            do {
                guard let data = raw as? Data else { throw CocoaError(.fileReadCorruptFile) }
                let entries = try JSONDecoder().decode([SavedSong].self, from: data)
                guard Set(entries.map(\.id)).count == entries.count else { throw CocoaError(.fileReadCorruptFile) }
                for entry in entries { try PlukiSongFile.validateStructure(entry.song) }
                savedSongs = entries.sorted { $0.savedAt > $1.savedAt }
            } catch {
                libraryReadable = false
                libraryError = "Pluki could not read saved music. The original data is protected on this device."
            }
        }
        guard unreadableDraft == nil else { return }
        activeSavedID = defaults.string(forKey: "pluki-active-saved-song").flatMap(UUID.init(uuidString:))
        if activeSavedID == nil,
           let bytes = defaults.data(forKey: Self.sampleBaselineKey),
           let baseline = try? JSONDecoder().decode(Song.self, from: bytes) {
            sampleBaseline = baseline
        }
    }

    private var unreadableDraft: Any?

    private func persist() {
        if let original = unreadableDraft {
            let backupKey = Self.saveKey + ".unreadable." + UUID().uuidString
            defaults.set(original, forKey: backupKey)
            guard let copy = defaults.object(forKey: backupKey) as? NSObject, copy.isEqual(original) else {
                libraryError = "Could not protect the previous draft. Please save this song in My Songs."
                return
            }
            unreadableDraft = nil
        }
        guard let data = try? JSONEncoder().encode(song) else {
            libraryError = "Could not save the working draft. Please save this song in My Songs."
            return
        }
        defaults.set(data, forKey: Self.saveKey)
        hasDraft = true
    }

    private func remember() {
        undoHistory.append(song)
        redoHistory.removeAll()
        if undoHistory.count > 40 { undoHistory.removeFirst() }
    }

    var canUndo: Bool { !undoHistory.isEmpty }
    var canRedo: Bool { !redoHistory.isEmpty }

    private func growSheetIfNeeded(_ updated: inout Song, through step: Int) {
        let length = updated.stepCount
        // Leave room ahead once a note enters the last four numbered beats.
        // Growth belongs to the note edit, so one Undo restores both together.
        guard length < Song.automaticSheetLimit, step >= length - 8 else { return }
        updated.sheetSteps = min(Song.automaticSheetLimit, length + 32)
    }

    func choose(_ instrument: Instrument) {
        chosen = instrument
        selectedID = nil
        erasing = false
    }

    func tap(step: Int, row: Int) -> MusicNote? {
        guard (0..<song.stepCount).contains(step), (0..<Self.pitches.count).contains(row) else { return nil }
        if let existing = song.notes.first(where: { $0.step == step && $0.row == row }) {
            if erasing {
                remember()
                song.notes.removeAll { $0.id == existing.id }
                selectedID = nil
            } else {
                selectedID = existing.id
            }
            return erasing ? nil : existing
        }
        if erasing { return nil }
        remember()
        let added = MusicNote(step: step, row: row, instrument: chosen, sound: placementSounds[chosen])
        var updated = song
        updated.notes.append(added)
        growSheetIfNeeded(&updated, through: step)
        song = updated
        selectedID = added.id
        return added
    }

    func move(id: UUID, horizontal: Int, vertical: Int) {
        guard let index = song.notes.firstIndex(where: { $0.id == id }) else { return }
        let old = song.notes[index]
        let newStep = max(0, min(song.stepCount - 1, old.step + horizontal))
        let newRow = max(0, min(Self.pitches.count - 1, old.row + vertical))
        guard newStep != old.step || newRow != old.row else { return }
        guard !song.notes.contains(where: { $0.id != id && $0.step == newStep && $0.row == newRow }) else { return }
        remember()
        var updated = song
        updated.notes[index].step = newStep
        updated.notes[index].row = newRow
        growSheetIfNeeded(&updated, through: newStep)
        song = updated
        selectedID = id
    }

    func remove(id: UUID) {
        guard song.notes.contains(where: { $0.id == id }) else { return }
        remember()
        song.notes.removeAll { $0.id == id }
        selectedID = nil
    }

    func undo() {
        guard let prior = undoHistory.popLast() else { return }
        redoHistory.append(song)
        song = prior
        selectedID = nil
    }

    func redo() {
        guard let next = redoHistory.popLast() else { return }
        undoHistory.append(song)
        song = next
        selectedID = nil
    }

    func clear() {
        guard !song.notes.isEmpty else { return }
        remember()
        song.notes.removeAll()
        selectedID = nil
    }

    func demo() {
        remember()
        let rows = [6,6,5,6,4,4,5,6,7,7,6,5,6,5,6,8]
        let sounds: [Instrument] = [.piano,.piano,.xylophone,.piano,.bells,.xylophone,
            .piano,.piano,.guitar,.guitar,.flute,.xylophone,.trumpet,.xylophone,.piano,.bells]
        song.notes = zip(rows, sounds).enumerated().map {
            MusicNote(step: $0.offset * 2, row: $0.element.0, instrument: $0.element.1)
        }
        selectedID = nil
    }
}
