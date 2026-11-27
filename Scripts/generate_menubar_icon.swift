#!/usr/bin/env swift
// Draws a simple monochrome "template" glyph for the macOS menu bar status item
// (three fader bars, same motif as the app icon but flattened to a silhouette).
// Usage: swift Scripts/generate_menubar_icon.swift <output-dir>

import AppKit
import Foundation

guard CommandLine.arguments.count > 1 else {
    print("usage: generate_menubar_icon.swift <output-dir>")
    exit(1)
}
let outputDir = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: outputDir, withIntermediateDirectories: true)

func drawGlyph(pixelSize: Int) -> NSImage {
    let dimension = CGFloat(pixelSize)
    let image = NSImage(size: NSSize(width: dimension, height: dimension))
    image.lockFocus()
    guard let ctx = NSGraphicsContext.current?.cgContext else {
        image.unlockFocus()
        return image
    }
    ctx.setFillColor(NSColor.black.cgColor)

    let barCount = 3
    let barWidth = dimension * 0.15
    let gap = dimension * 0.16
    let totalWidth = CGFloat(barCount) * barWidth + CGFloat(barCount - 1) * gap
    let startX = (dimension - totalWidth) / 2
    let trackTop = dimension * 0.12
    let trackBottom = dimension * 0.88
    let trackHeight = trackBottom - trackTop
    let levels: [CGFloat] = [0.35, 0.75, 0.55]

    for i in 0..<barCount {
        let x = startX + CGFloat(i) * (barWidth + gap)
        let fillHeight = trackHeight * levels[i]
        let fillRect = CGRect(x: x, y: trackTop, width: barWidth, height: fillHeight)
        let fillPath = CGPath(roundedRect: fillRect, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil)
        ctx.addPath(fillPath)
        ctx.fillPath()

        let capHeight = barWidth * 0.6
        let capWidth = barWidth * 2.1
        let capY = trackTop + fillHeight - capHeight / 2
        let capRect = CGRect(x: x - (capWidth - barWidth) / 2, y: capY, width: capWidth, height: capHeight)
        let capPath = CGPath(roundedRect: capRect, cornerWidth: capHeight / 2, cornerHeight: capHeight / 2, transform: nil)
        ctx.addPath(capPath)
        ctx.fillPath()
    }

    image.unlockFocus()
    return image
}

func write(_ image: NSImage, name: String) {
    guard let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
          let data = rep.representation(using: .png, properties: [:]) else { return }
    let path = (outputDir as NSString).appendingPathComponent(name)
    try? data.write(to: URL(fileURLWithPath: path))
    print("wrote \(path)")
}

write(drawGlyph(pixelSize: 18), name: "MenuBarIcon.png")
write(drawGlyph(pixelSize: 36), name: "MenuBarIcon@2x.png")
