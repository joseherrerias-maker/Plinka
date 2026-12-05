import SwiftUI
import UIKit

/// Measured from the exact samples mixed for this note, including release.
struct SoundInterval {
    let start: Double
    let end: Double

    func progress(at seconds: Double?) -> CGFloat? {
        guard let seconds, seconds >= start, seconds < end else { return nil }
        return CGFloat((seconds - start) / (end - start))
    }
}

/// When notes share a column, keep marks on their own side of the midpoint.
struct IndicatorSpacing {
    var above: Int?
    var below: Int?

    static func column(_ notes: [MusicNote]) -> [UUID: IndicatorSpacing] {
        let rows = Set(notes.map(\.row)).sorted()
        var result: [UUID: IndicatorSpacing] = [:]
        for note in notes where note.settings != NoteSound() {
            result[note.id] = IndicatorSpacing(
                above: rows.last(where: { $0 < note.row }).map { note.row - $0 },
                below: rows.first(where: { $0 > note.row }).map { $0 - note.row })
        }
        return result
    }
}

enum SoundMarks {
    private static let blue = UIColor(red: 0.08, green: 0.37, blue: 0.71, alpha: 1).cgColor
    private static let paleBlue = UIColor(red: 0.76, green: 0.84, blue: 0.94, alpha: 1).cgColor
    private static let purple = UIColor(red: 0.43, green: 0.20, blue: 0.68, alpha: 1).cgColor
    private static let green = UIColor(red: 0.08, green: 0.49, blue: 0.32, alpha: 1).cgColor
    private static let paleGreen = UIColor(red: 0.68, green: 0.88, blue: 0.74, alpha: 1).cgColor
    private static let paper = UIColor.white.cgColor

    private static func pill(_ rect: CGRect, color: CGColor, in ctx: CGContext) {
        let r = min(rect.width, rect.height) / 2
        ctx.setFillColor(color)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil))
        ctx.fillPath()
    }

    enum Mark {
        case range(SoundStep), fine(SoundStep), length(SoundLength)
    }

    static func draw(_ mark: Mark, at center: CGPoint, unit: CGFloat, progress: CGFloat? = nil, in ctx: CGContext) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.translateBy(x: center.x, y: center.y)
        ctx.scaleBy(x: unit, y: unit)
        switch mark {
        case let .range(step) where step != .center:
            pill(CGRect(x: -0.58, y: -0.53, width: 1.16, height: 1.06), color: paper, in: ctx)
            for i in 0..<3 {
                let active = i == (step == .down ? 2 : 0)
                pill(CGRect(x: -0.46, y: CGFloat(i - 1) * 0.29 - 0.105, width: 0.92, height: 0.21),
                     color: active ? blue : paleBlue, in: ctx)
            }
        case let .fine(step) where step != .center:
            pill(CGRect(x: -0.55, y: -0.55, width: 1.1, height: 1.1), color: paper, in: ctx)
            pill(CGRect(x: -0.47, y: -0.47, width: 0.94, height: 0.94), color: purple, in: ctx)
            pill(CGRect(x: -0.28, y: -0.075, width: 0.56, height: 0.15), color: paper, in: ctx)
            if step == .up {
                pill(CGRect(x: -0.075, y: -0.28, width: 0.15, height: 0.56), color: paper, in: ctx)
            }
        case let .length(length) where length != .normal:
            let width: CGFloat = length == .short ? 0.95 : 2.15
            let bar = CGRect(x: -width / 2, y: -0.16, width: width, height: 0.32)
            pill(bar.insetBy(dx: -0.07, dy: -0.07), color: paper, in: ctx)
            pill(bar, color: progress == nil ? green : paleGreen, in: ctx)
            if let progress {
                ctx.clip(to: CGRect(x: bar.minX, y: bar.minY, width: width * progress, height: bar.height))
                pill(bar, color: green, in: ctx)
            }
        default: break
        }
    }

    static func sticker(_ sound: NoteSound, in rect: CGRect, row: CGFloat, spacing: IndicatorSpacing,
                        progress: CGFloat?, context: CGContext) {
        let side = rect.width
        let crowded = spacing.above == 1 || spacing.below == 1
        let unit = min(side * 0.32, max(10, side * 0.22), crowded ? max(6, row * 0.9) : side)
        let dx = side * 0.47 - unit * 0.56
        let top = spacing.above.map { max(rect.minY, rect.midY - CGFloat($0) * row / 2) } ?? rect.minY
        let bottom = spacing.below.map { min(rect.maxY, rect.midY + CGFloat($0) * row / 2) } ?? rect.maxY
        let y = top + unit * 0.55
        if sound.octave != .center {
            draw(.range(sound.octave), at: CGPoint(x: rect.midX + dx, y: y), unit: unit, in: context)
        }
        if sound.fine != .center {
            draw(.fine(sound.fine), at: CGPoint(x: rect.midX - dx, y: y), unit: unit, in: context)
        }
        if sound.length != .normal {
            draw(.length(sound.length), at: CGPoint(x: rect.midX, y: bottom - unit * 0.23),
                 unit: unit, progress: progress, in: context)
        }
    }
}

struct SoundMarkSymbol: View {
    let mark: SoundMarks.Mark
    var body: some View {
        Canvas { graphics, size in
            graphics.withCGContext {
                SoundMarks.draw(mark, at: CGPoint(x: size.width / 2, y: size.height / 2), unit: 16, in: $0)
            }
        }.frame(width: 42, height: 22).accessibilityHidden(true)
    }
}

struct StickerMarks: View {
    let sound: NoteSound
    let row: CGFloat
    var spacing = IndicatorSpacing()
    var progress: CGFloat? = nil

    var body: some View {
        Canvas { graphics, size in
            graphics.withCGContext {
                SoundMarks.sticker(sound, in: CGRect(origin: .zero, size: size), row: row,
                                   spacing: spacing, progress: progress, context: $0)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

#if DEBUG
extension Song {
    static var indicatorExample: Song {
        // Two columns of separated sounds followed by one adjacent-pitch chord.
        Song(title: "See Your Sound", tempo: 65, loop: true, notes: [
            MusicNote(step: 0, row: 0, instrument: .guitar),
            MusicNote(step: 0, row: 4, instrument: .violin,
                      sound: NoteSound(octave: .up, fine: .down, length: .long)),
            MusicNote(step: 0, row: 8, instrument: .guitar, sound: NoteSound(length: .short)),
            MusicNote(step: 1, row: 0, instrument: .guitar, sound: NoteSound(octave: .down)),
            MusicNote(step: 1, row: 4, instrument: .guitar, sound: NoteSound(fine: .down)),
            MusicNote(step: 1, row: 8, instrument: .guitar, sound: NoteSound(length: .long)),
            MusicNote(step: 2, row: 0, instrument: .guitar, sound: NoteSound(octave: .up)),
            MusicNote(step: 2, row: 4, instrument: .guitar, sound: NoteSound(fine: .up)),
            MusicNote(step: 3, row: 4, instrument: .flute, sound: NoteSound(octave: .down, fine: .up, length: .short)),
            MusicNote(step: 3, row: 5, instrument: .cello, sound: NoteSound(octave: .up, fine: .down, length: .long))
        ])
    }
}
#endif
