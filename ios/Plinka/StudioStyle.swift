import CoreGraphics
import Foundation

#if canImport(UIKit)
import SwiftUI
import UIKit

enum PlukiStyle {
    static let ink = Color(red: 0.098, green: 0.204, blue: 0.318)
    static let green = Color(red: 0.092, green: 0.635, blue: 0.315)
    static let blue = Color(red: 0.086, green: 0.445, blue: 0.605)
    static let paper = Color(red: 0.988, green: 0.973, blue: 0.929)
    static let mint = Color(red: 0.749, green: 0.890, blue: 0.894)
    static let selected = Color(red: 0.863, green: 0.929, blue: 0.937)
    static let honey = Color(red: 1, green: 0.901, blue: 0.688)
    static let lavender = Color(red: 0.89, green: 0.841, blue: 0.961)
}

struct StudioPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.82 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

extension View {
    func studioSurface(_ color: Color = PlukiStyle.paper, radius: CGFloat = 18) -> some View {
        background(color, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(.white.opacity(0.52), lineWidth: 1).allowsHitTesting(false))
            .shadow(color: PlukiStyle.ink.opacity(0.10), radius: 2, y: 2)
    }

    func studioPage() -> some View {
        scrollContentBackground(.hidden)
            .background(PlukiStyle.mint.ignoresSafeArea())
            .foregroundStyle(PlukiStyle.ink)
            .tint(PlukiStyle.blue)
            .toolbarBackground(PlukiStyle.mint, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }
}

struct StudioBackdrop: View {
    var body: some View {
        GeometryReader { geometry in
            Image("studio-room").resizable().scaledToFill()
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped().overlay(PlukiStyle.mint.opacity(0.13))
        }.ignoresSafeArea().accessibilityHidden(true)
    }
}

#endif

/// Paths follow the flat character in IMG_0528(1).jpeg, in its own local coordinates.
/// The audio renderer and the live view use the same joints, silhouette and beat pose.
enum PlukiCharacter {
    static let green = CGColor(srgbRed: 0.349, green: 0.710, blue: 0.420, alpha: 1)
    static let navy = CGColor(srgbRed: 0.112, green: 0.194, blue: 0.270, alpha: 1)

    private static let silhouette: CGPath = {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 305, y: 199))
        p.addLine(to: CGPoint(x: 305, y: 65))
        p.addQuadCurve(to: CGPoint(x: 325, y: 37), control: CGPoint(x: 305, y: 43))
        p.addLine(to: CGPoint(x: 427, y: 11))
        p.addQuadCurve(to: CGPoint(x: 451, y: 29), control: CGPoint(x: 450, y: 6))
        p.addLine(to: CGPoint(x: 451, y: 79))
        p.addQuadCurve(to: CGPoint(x: 434, y: 100), control: CGPoint(x: 451, y: 95))
        p.addLine(to: CGPoint(x: 351, y: 120))
        p.addLine(to: CGPoint(x: 351, y: 223))
        p.addCurve(to: CGPoint(x: 318, y: 313), control1: CGPoint(x: 368, y: 248), control2: CGPoint(x: 354, y: 290))
        p.addCurve(to: CGPoint(x: 222, y: 298), control1: CGPoint(x: 284, y: 331), control2: CGPoint(x: 241, y: 325))
        p.addCurve(to: CGPoint(x: 225, y: 229), control1: CGPoint(x: 206, y: 277), control2: CGPoint(x: 209, y: 251))
        p.addQuadCurve(to: CGPoint(x: 305, y: 199), control: CGPoint(x: 254, y: 191))
        p.closeSubpath()
        return p
    }()

    static func draw(in context: CGContext, rect: CGRect, beat: Double?, blink: Bool = false,
                     reduced: Bool = false, finish: CGFloat = 0) {
        let b = CGFloat(beat ?? 0)
        let moving = beat != nil && !reduced
        let sway: CGFloat = moving ? sin(b * .pi) : 0
        let lift: CGFloat = moving ? pow(abs(sin(b * .pi)), 2) : 0
        let accent: CGFloat = moving && Int(b) % 8 == 7 ? lift * 13 : 0
        let rise = lift * 5 + accent + (reduced ? 0 : finish * 13)
        let scale = min(rect.width / 320, rect.height / 370)
        context.saveGState()
        defer { context.restoreGState() }
        context.translateBy(x: rect.midX, y: rect.maxY)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -315, y: -350)
        context.translateBy(x: 282, y: 307 - rise)
        context.rotate(by: sway * 0.072)
        context.translateBy(x: -282, y: -307)
        context.setLineCap(.round)
        context.setStrokeColor(green)
        func limb(_ x: CGFloat, _ y: CGFloat, _ cx: CGFloat, _ cy: CGFloat,
                  _ endX: CGFloat, _ endY: CGFloat, turn: CGFloat) {
            context.saveGState()
            context.translateBy(x: x, y: y)
            context.rotate(by: turn)
            context.move(to: .zero)
            context.addQuadCurve(to: CGPoint(x: endX-x, y: endY-y), control: CGPoint(x: cx-x, y: cy-y))
            context.strokePath()
            context.restoreGState()
        }
        context.setLineWidth(18)
        limb(237, 233, 187, 216, 190, 188, turn: sway * 0.23)
        let welcome: CGFloat = moving && b < 2 ? sin(b * .pi * 2) * 0.20 : 0
        limb(348, 234, 381, 213, 382, 183, turn: sway * 0.29 + welcome)
        limb(258, 309, 255, 320, 251, 331, turn: sway * 0.56)
        limb(309, 307, 316, 320, 323, 331, turn: -sway * 0.56)
        context.setFillColor(green)
        context.addPath(silhouette)
        context.fillPath()
        context.setFillColor(navy)
        let eye: CGFloat = blink ? 4 : 23
        for (x, y) in [(261.5, 244.0), (307.5, 239.0)] {
            context.fillEllipse(in: CGRect(x: x-7.8, y: y-eye/2, width: 15.6, height: eye))
        }
        context.setStrokeColor(navy)
        context.setLineWidth(6)
        context.move(to: CGPoint(x: 272, y: 267))
        context.addQuadCurve(to: CGPoint(x: 303, y: reduced && beat != nil ? 261 : 265),
                             control: CGPoint(x: 286, y: 286))
        context.strokePath()
    }
}

#if canImport(UIKit)
struct PlukiMascot: View {
    var dancing = false
    var beat: () -> Double? = { nil }
    var finished: Date?
    var calm = false
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scenePhase
    @State private var finishing = false
    @State private var blink = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: scenePhase != .active || reduced || !(dancing || finishing))) { frame in
            Canvas { graphics, size in
                graphics.withCGContext { context in
                    let age = finished.map { frame.date.timeIntervalSince($0) } ?? 1
                    let hop = finishing && age >= 0 && age < 0.36 ? CGFloat(sin(age / 0.36 * .pi)) : 0
                    PlukiCharacter.draw(in: context, rect: CGRect(origin: .zero, size: size),
                                        beat: dancing ? beat() : nil, blink: blink,
                                        reduced: reduced, finish: hop)
                }
            }
        }
        .task(id: finished) {
            guard finished != nil, !reduced else { return }
            finishing = true
            try? await Task.sleep(for: .milliseconds(380))
            if !Task.isCancelled { finishing = false }
        }
        .task(id: scenePhase == .active && !calm && !reduced) {
            blink = false
            guard scenePhase == .active, !calm, !reduced else { return }
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(Double.random(in: 3.6...5.8)))
                    blink = true
                    try await Task.sleep(for: .milliseconds(135))
                    blink = false
                } catch { break }
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

@MainActor
enum StudioOpening {
    static var hasPlayed = false
}

struct StudioPageTitle: View {
    let title: String
    var body: some View {
        HStack(spacing: 5) {
            PlukiMascot(calm: true).frame(width: 24, height: 32)
            Text(title).font(.system(.headline, design: .rounded, weight: .bold))
        }.foregroundStyle(PlukiStyle.ink)
    }
}

struct StudioRowLabel: View {
    let title: String
    let symbol: String
    let color: Color
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold))
                .foregroundStyle(color).frame(width: 34, height: 34)
                .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            Text(title).font(.system(.body, design: .rounded, weight: .semibold))
            Spacer(minLength: 0)
        }.frame(minHeight: 44).contentShape(Rectangle())
    }
}

struct StudioSection<Content: View>: View {
    var title: String?
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title).font(.system(.headline, design: .rounded, weight: .bold)).padding(.leading, 4)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 4) { content }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .studioSurface(radius: 18)
        }
    }
}
#endif
