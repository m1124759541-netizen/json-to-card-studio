import Foundation
import AppKit
import CoreGraphics

// MARK: - Daily Vocab Card CLI Runner
// Usage: swift run_daily_vocab.swift --date YYYY-MM-DD --dir /path/to/每日词包 --json /path/to/payload.json

let colPaper    = NSColor(red: 0xEA/255.0, green: 0xED/255.0, blue: 0xE7/255.0, alpha: 1.0)
let colCard     = NSColor(red: 0xFB/255.0, green: 0xFA/255.0, blue: 0xF6/255.0, alpha: 1.0)
let colInk      = NSColor(red: 0x1A/255.0, green: 0x24/255.0, blue: 0x30/255.0, alpha: 1.0)
let colInkSoft  = NSColor(red: 0x3D/255.0, green: 0x4A/255.0, blue: 0x57/255.0, alpha: 1.0)
let colRed      = NSColor(red: 0xB3/255.0, green: 0x3A/255.0, blue: 0x2B/255.0, alpha: 1.0)
let colRedHi    = NSColor(red: 0xB3/255.0, green: 0x3A/255.0, blue: 0x2B/255.0, alpha: 0.16)
let colRedTint  = NSColor(red: 0xB3/255.0, green: 0x3A/255.0, blue: 0x2B/255.0, alpha: 0.08)
let colTeal     = NSColor(red: 0x2F/255.0, green: 0x5D/255.0, blue: 0x63/255.0, alpha: 1.0)
let colTealHi   = NSColor(red: 0x2F/255.0, green: 0x5D/255.0, blue: 0x63/255.0, alpha: 0.16)
let colTealTint = NSColor(red: 0x2F/255.0, green: 0x5D/255.0, blue: 0x63/255.0, alpha: 0.09)
let colLine     = NSColor(red: 0xCF/255.0, green: 0xD4/255.0, blue: 0xCC/255.0, alpha: 1.0)
let colMuted    = NSColor(red: 0x6E/255.0, green: 0x7A/255.0, blue: 0x75/255.0, alpha: 1.0)
let colCallout  = NSColor(red: 0xF4/255.0, green: 0xF0/255.0, blue: 0xE8/255.0, alpha: 1.0)
let colWhite    = NSColor.white

print("Daily vocab template archived.")
