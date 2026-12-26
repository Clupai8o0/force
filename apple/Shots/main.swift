import AppKit
import ForceCore
import SwiftUI

// Draws the Mac screens to PNG files without putting anything on the display: `./force shots`.
// Usage: Shots FOLDER

let out = URL(filePath: CommandLine.arguments[1], directoryHint: .isDirectory)
let data = FileManager.default.temporaryDirectory.appending(path: "force-shots-\(UUID())", directoryHint: .isDirectory)
defer {
    try? FileManager.default.removeItem(at: data)
}

let list = """
# Hike the coast track in March
Weigh-in @ 7:00
Brush teeth @ 7:05
Gym @ mon-fri 18:00
> So my back stops hurting
Brush and floss @ 21:45
Water, 3 litres
> So I have the energy for a long walk after work and at the weekend
Ten-minute walk after every meal, including the ones eaten standing up in the kitchen
Read
"""

func shoot(_ name: String, _ size: NSSize, _ view: some View) throws
{
    let host = NSHostingView(rootView: view.preferredColorScheme(.dark))
    host.sizingOptions = []
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: .darkAqua)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date() + 0.3)
    let picture = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
    host.cacheDisplay(in: host.bounds, to: picture)
    try picture.representation(using: .png, properties: [:])!.write(to: out.appending(path: name + ".png"))
}

try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let small = NSSize(width: 440, height: 680)

let model = ForceModel(folder: data)
try shoot("mac-first", small, RootView(model: model) {})

// On the list for a week, so there are days to look back at.
try Store(folder: data).save(text: list, today: Day.adding(-6, to: model.today))
model.reopen()
model.screen = .list
for item in model.items.prefix(2) {
    model.toggle(item)
}
try shoot("mac-list", small, RootView(model: model) {})
model.move(by: -1)
try shoot("mac-yesterday", small, RootView(model: model) {})
model.goToToday()
model.showsWeek = true
try shoot("mac-week", small, RootView(model: model) {})
model.showsWeek = false
model.screen = .edit
try shoot("mac-edit", small, RootView(model: model) {})
model.screen = .settings
try shoot("mac-settings", small, RootView(model: model) {
    Toggle("Open when I log in", isOn: .constant(true))
})
try shoot("mac-takeover", NSSize(width: 1512, height: 982), ListView(model: model) {}.padding(.vertical, 56).background(Ash.bg))
try shoot("mac-takeover-small", NSSize(width: 640, height: 480), ListView(model: model) {}.padding(.vertical, 56).background(Ash.bg))

// With no optional words, the list keeps its original layout.
let plain = list.split(separator: "\n").filter { !$0.hasPrefix("# ") && !$0.hasPrefix(">") }.joined(separator: "\n")
try Store(folder: data).save(text: plain, today: model.today)
model.reopen()
model.screen = .list
try shoot("mac-plain", small, RootView(model: model) {})
