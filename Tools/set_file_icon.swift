// Setzt das Finder-Icon einer Datei (hier: der DMG). Aufruf: swift Tools/set_file_icon.swift <icns> <datei>
import AppKit

let args = CommandLine.arguments
guard args.count == 3, let image = NSImage(contentsOfFile: args[1]) else { exit(1) }
exit(NSWorkspace.shared.setIcon(image, forFile: args[2], options: []) ? 0 : 1)
