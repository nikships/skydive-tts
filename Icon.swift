import AppKit
import SwiftUI

struct Tile: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 186, style: .continuous)
        ZStack {
            shape.fill(Theme.night)
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.06), .white.opacity(0.22)],
                                              startPoint: .top, endPoint: .bottom), lineWidth: 3)
            Blossom(size: 660)
        }
        .frame(width: 824, height: 824)
        .frame(width: 1024, height: 1024)
    }
}

@main
struct Icon {
    @MainActor static func main() throws {
        let folder = URL(filePath: ".build/TTS.iconset")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for size in [16, 32, 128, 256, 512] {
            for scale in [1, 2] {
                let renderer = ImageRenderer(content: Tile())
                renderer.scale = CGFloat(size * scale) / 1024
                let bitmap = NSBitmapImageRep(cgImage: renderer.cgImage!)
                let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
                try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appending(path: name))
            }
        }
    }
}
