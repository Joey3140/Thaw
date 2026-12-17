//
//  CapturedImagePixelBytesTests.swift
//  Project: Thaw
//
//  Copyright (Thaw) © 2026 Toni Förster
//  Licensed under the GNU GPLv3

import CoreGraphics
import Testing
@testable import Thaw

/// Covers the pixel memory the image cache reports in its status log.
///
/// The old estimate charged a flat 100 KB per cached image. A 2x menu bar icon
/// holds a few KB of pixels, so the line overstated memory many times over.
@Suite("Captured image pixel bytes")
struct CapturedImagePixelBytesTests {
    private typealias CapturedImage = MenuBarItemImageCache.CapturedImage

    @Test("An image's pixel bytes are its row length times its height")
    func singleImage() throws {
        let cgImage = try makeOpaqueImage(width: 44, height: 48)
        let image = CapturedImage(cgImage: cgImage, scale: 2)

        #expect(image.pixelByteCount == cgImage.bytesPerRow * 48)
        #expect(image.pixelByteCount >= 44 * 48 * 4)
    }

    @Test("Distinct images add up")
    func distinctImagesSum() throws {
        let small = try CapturedImage(cgImage: makeOpaqueImage(width: 10, height: 10), scale: 1)
        let large = try CapturedImage(cgImage: makeOpaqueImage(width: 40, height: 20), scale: 2)

        #expect(CapturedImage.totalPixelBytes(of: [small, large]) == small.pixelByteCount + large.pixelByteCount)
    }

    @Test("A buffer held under two keys counts once")
    func sharedBufferCountsOnce() throws {
        // A display snapshot holds the same CGImage as the live cache entry.
        let cgImage = try makeOpaqueImage(width: 32, height: 32)
        let live = CapturedImage(cgImage: cgImage, scale: 2)
        let snapshot = CapturedImage(cgImage: cgImage, scale: 2)
        let other = try CapturedImage(cgImage: makeOpaqueImage(width: 8, height: 8), scale: 1)

        let total = CapturedImage.totalPixelBytes(of: [live, snapshot, other])

        #expect(total == live.pixelByteCount + other.pixelByteCount)
    }

    @Test("No images is no memory")
    func emptyIsZero() {
        #expect(CapturedImage.totalPixelBytes(of: []) == 0)
    }
}
