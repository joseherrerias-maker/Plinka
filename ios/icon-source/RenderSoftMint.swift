import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

@main
enum RenderSoftMint {
    static func main() throws {
        let size = 1024
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        guard let context = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                                      bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
            throw CocoaError(.fileWriteUnknown)
        }
        context.translateBy(x: 0, y: CGFloat(size))
        context.scaleBy(x: 1, y: -1)
        let background = CGGradient(colorSpace: space, colorComponents: [
            216/255, 240/255, 239/255, 1,
            0.749, 0.890, 0.894, 1,
            164/255, 207/255, 209/255, 1
        ], locations: [0, 0.5, 1], count: 3)!
        context.drawLinearGradient(background, start: .zero, end: CGPoint(x: size, y: size), options: [])
        let light = CGGradient(colorSpace: space, colorComponents: [1,1,1,0.15, 1,1,1,0],
                               locations: [0,1], count: 2)!
        let center = CGPoint(x: 170, y: 132)
        context.drawRadialGradient(light, startCenter: center, startRadius: 0,
                                   endCenter: center, endRadius: 610, options: [])
        context.saveGState()
        context.translateBy(x: 480, y: 825)
        context.scaleBy(x: 150, y: 16)
        let shadow = CGGradient(colorSpace: space, colorComponents: [0.14,0.30,0.32,0.16, 0.14,0.30,0.32,0],
                                locations: [0,1], count: 2)!
        context.drawRadialGradient(shadow, startCenter: .zero, startRadius: 0,
                                   endCenter: .zero, endRadius: 1, options: [])
        context.restoreGState()
        // A still pose with a visible height of 245/400 of the square.
        PlukiCharacter.draw(in: context, rect: CGRect(x: 208, y: 141, width: 608, height: 704), beat: nil)
        guard let image = context.makeImage(),
              let destination = CGImageDestinationCreateWithURL(
                URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    }
}
