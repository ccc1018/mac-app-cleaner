#!/usr/bin/env swift
import Foundation
import AppKit

guard CommandLine.arguments.count >= 3 else {
    fputs("Usage: make_icns.swift <input_image> <output_png_1024>\n", stderr)
    exit(1)
}

let inputPath = CommandLine.arguments[1]
let outputPath = CommandLine.arguments[2]

guard let sourceImage = NSImage(contentsOfFile: inputPath) else {
    fputs("Error: Could not load image at \(inputPath)\n", stderr)
    exit(1)
}

let canvasSize = CGSize(width: 1024, height: 1024)
// macOS HIG standard icon grid: 824x824 rounded rect centered in 1024x1024 with ~185.4pt corner radius
let iconSize: CGFloat = 824
let inset: CGFloat = (1024 - iconSize) / 2.0
let iconRect = CGRect(x: inset, y: inset, width: iconSize, height: iconSize)
let cornerRadius: CGFloat = 185.4

guard let bitmapRep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: 1024,
    pixelsHigh: 1024,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fputs("Error: Could not create bitmap representation\n", stderr)
    exit(1)
}

NSGraphicsContext.saveGraphicsState()
let context = NSGraphicsContext(bitmapImageRep: bitmapRep)!
NSGraphicsContext.current = context
context.imageInterpolation = .high

// Clear background
NSColor.clear.setFill()
CGRect(origin: .zero, size: canvasSize).fill()

// Subtle macOS icon drop shadow
let shadow = NSShadow()
shadow.shadowColor = NSColor.black.withAlphaComponent(0.24)
shadow.shadowOffset = NSSize(width: 0, height: -14)
shadow.shadowBlurRadius = 24
shadow.set()

let roundedPath = NSBezierPath(roundedRect: iconRect, xRadius: cornerRadius, yRadius: cornerRadius)
NSColor.white.setFill()
roundedPath.fill()

// Reset shadow and clip to rounded rect for the artwork
NSGraphicsContext.current?.cgContext.setShadow(offset: .zero, blur: 0, color: nil)
roundedPath.addClip()

sourceImage.draw(
    in: iconRect,
    from: CGRect(origin: .zero, size: sourceImage.size),
    operation: .sourceOver,
    fraction: 1.0
)

// Subtle top inner highlight ring for glossy Apple HIG polish
NSColor.white.withAlphaComponent(0.22).setStroke()
roundedPath.lineWidth = 3
roundedPath.stroke()

NSGraphicsContext.restoreGraphicsState()

guard let pngData = bitmapRep.representation(using: .png, properties: [:]) else {
    fputs("Error: Failed to encode PNG\n", stderr)
    exit(1)
}

try pngData.write(to: URL(fileURLWithPath: outputPath))
print("Saved macOS-styled 1024x1024 icon to \(outputPath)")
