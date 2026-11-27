#!/usr/bin/env swift
// Draws the Levelly app icon procedurally and writes a macOS .iconset folder.
// Usage: swift Scripts/generate_icon.swift <output.iconset>

import AppKit
import Foundation

guard CommandLine.arguments.count > 1 else {
    print("usage: generate_icon.swift <output.iconset>")
    exit(1)
}
let outputDir = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: outputDir, withIntermediateDirectories: true)

struct Size { let px: Int; let name: String }
let sizes: [Size] = [
    .init(px: 16, name: "icon_16x16.png"),
    .init(px: 32, name: "icon_16x16@2x.png"),
    .init(px: 32, name: "icon_32x32.png"),
    .init(px: 64, name: "icon_32x32@2x.png"),
    .init(px: 128, name: "icon_128x128.png"),
    .init(px: 256, name: "icon_128x128@2x.png"),
    .init(px: 256, name: "icon_256x256.png"),
    .init(px: 512, name: "icon_256x256@2x.png"),
    .init(px: 512, name: "icon_512x512.png"),
    .init(px: 1024, name: "icon_512x512@2x.png"),
]

func drawIcon(size: Int) -> NSImage {
    let dimension = CGFloat(size)
    let image = NSImage(size: NSSize(width: dimension, height: dimension))
    image.lockFocus()
    guard let ctx = NSGraphicsContext.current?.cgContext else {
        image.unlockFocus()
        return image
    }

    let rect = CGRect(x: 0, y: 0, width: dimension, height: dimension)
    let cornerRadius = dimension * 0.225
    let path = CGPath(roundedRect: rect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)

    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()

    let colors = [
        NSColor(calibratedRed: 0.29, green: 0.20, blue: 0.86, alpha: 1).cgColor,
        NSColor(calibratedRed: 0.55, green: 0.24, blue: 0.86, alpha: 1).cgColor
    ]
    let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(
        gradient,
        start: CGPoint(x: 0, y: dimension),
        end: CGPoint(x: dimension, y: 0),
        options: []
    )

    // Subtle top highlight for depth.
    ctx.setFillColor(NSColor.white.withAlphaComponent(0.08).cgColor)
    ctx.fill(CGRect(x: 0, y: dimension * 0.55, width: dimension, height: dimension * 0.45))

    ctx.restoreGState()

    // Three level bars with a slider "cap" each, evoking a mixer / equalizer.
    let barCount = 3
    let barWidth = dimension * 0.13
    let gap = dimension * 0.135
    let totalWidth = CGFloat(barCount) * barWidth + CGFloat(barCount - 1) * gap
    let startX = (dimension - totalWidth) / 2
    let trackTop = dimension * 0.22
    let trackBottom = dimension * 0.78
    let trackHeight = trackBottom - trackTop

    // Levels (0 = bottom of track, 1 = top), mimicking "even it out" — none maxed, none silent.
    let levels: [CGFloat] = [0.38, 0.72, 0.52]

    for i in 0..<barCount {
        let x = startX + CGFloat(i) * (barWidth + gap)
        let trackRect = CGRect(x: x, y: trackTop, width: barWidth, height: trackHeight)
        let trackPath = CGPath(roundedRect: trackRect, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil)
        ctx.setFillColor(NSColor.white.withAlphaComponent(0.22).cgColor)
        ctx.addPath(trackPath)
        ctx.fillPath()

        let fillHeight = trackHeight * levels[i]
        let fillRect = CGRect(x: x, y: trackTop, width: barWidth, height: fillHeight)
        let fillPath = CGPath(roundedRect: fillRect, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil)
        ctx.setFillColor(NSColor.white.cgColor)
        ctx.addPath(fillPath)
        ctx.fillPath()

        // Slider cap (small rounded rect) sitting at the top of the fill.
        let capHeight = barWidth * 0.55
        let capWidth = barWidth * 2.0
        let capY = trackTop + fillHeight - capHeight / 2
        let capRect = CGRect(x: x - (capWidth - barWidth) / 2, y: capY, width: capWidth, height: capHeight)
        let capPath = CGPath(roundedRect: capRect, cornerWidth: capHeight / 2, cornerHeight: capHeight / 2, transform: nil)
        ctx.setFillColor(NSColor(calibratedWhite: 1, alpha: 1).cgColor)
        ctx.addPath(capPath)
        ctx.fillPath()
        ctx.setStrokeColor(NSColor(calibratedRed: 0.29, green: 0.20, blue: 0.86, alpha: 1).cgColor)
        ctx.setLineWidth(max(1, dimension * 0.01))
        ctx.addPath(capPath)
        ctx.strokePath()
    }

    image.unlockFocus()
    return image
}

for s in sizes {
    let image = drawIcon(size: s.px)
    guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
          let data = rep.representation(using: .png, properties: [:]) else {
        continue
    }
    let path = (outputDir as NSString).appendingPathComponent(s.name)
    try? data.write(to: URL(fileURLWithPath: path))
    print("wrote \(path)")
}
