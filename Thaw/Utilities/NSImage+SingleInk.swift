//
//  NSImage+SingleInk.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import AppKit

extension NSImage {
    /// Whether every visible pixel is one grey ink, so the image can be drawn as a template.
    /// False for a coloured image, an empty one, or one that can't be drawn.
    nonisolated var isSingleInk: Bool {
        guard let cgImage = cgImage(forProposedRect: nil, context: nil, hints: nil),
              let context = CGContext(
                  data: nil,
                  width: cgImage.width,
                  height: cgImage.height,
                  bitsPerComponent: 8,
                  bytesPerRow: cgImage.width * 4,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              ),
              let data = context.data
        else { return false }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
        let pixels = data.bindMemory(to: UInt8.self, capacity: cgImage.width * cgImage.height * 4)
        var inked = 0
        for index in stride(from: 0, to: cgImage.width * cgImage.height * 4, by: 4) where pixels[index + 3] > 32 {
            let red = Int(pixels[index])
            let green = Int(pixels[index + 1])
            let blue = Int(pixels[index + 2])
            guard max(red, green, blue) - min(red, green, blue) <= 24 else { return false }
            inked += 1
        }
        return inked > 0
    }
}
