import Foundation
import Metal
import CozyCore

/// A theme's characters as the marks' pass samples them: a 2D array texture of `r8Unorm`, a slice a character in the
/// set's order, its four mip levels the file's four levels (R1), the largest first, none generated.
enum GlyphCharAtlas {
    /// The texture of `chars` drawn for `cell` (density 1's); nil when the images do not fit the cell, when the set
    /// has no character or more than `GlyphCaps.chars`, or when the device gives none.
    static func texture(of chars: GlyphChars, cell: GlyphCellSize, device: MTLDevice) -> MTLTexture? {
        let count = chars.count
        // An image is empty for images that do not fit the cell, and the first is as much as any.
        guard (1...GlyphCaps.chars).contains(count), !chars.image(0, level: 0, cell: cell).isEmpty else { return nil }
        let largest = GlyphChars.side(of: cell, level: 0)
        let descriptor = MTLTextureDescriptor()
        descriptor.textureType = .type2DArray
        descriptor.pixelFormat = .r8Unorm
        descriptor.width = largest.width
        descriptor.height = largest.height
        descriptor.arrayLength = count
        descriptor.mipmapLevelCount = GlyphChars.levels
        descriptor.usage = .shaderRead
        descriptor.storageMode = device.hasUnifiedMemory ? .shared : .managed
        guard let texture = device.makeTexture(descriptor: descriptor) else { return nil }
        texture.label = "glyph characters"
        for level in 0..<GlyphChars.levels {
            let side = GlyphChars.side(of: cell, level: level)
            for i in 0..<count {
                let image = chars.image(i, level: level, cell: cell)
                guard image.count == side.width * side.height else { return nil }
                image.withUnsafeBytes {
                    texture.replace(
                        region: MTLRegionMake2D(0, 0, side.width, side.height), mipmapLevel: level, slice: i,
                        withBytes: $0.baseAddress!, bytesPerRow: side.width, bytesPerImage: image.count)
                }
            }
        }
        return texture
    }
}
