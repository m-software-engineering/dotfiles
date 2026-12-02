// Keeps wallpaper operations on AppKit so each connected display can be checked and configured.
import AppKit
import Foundation

let args = CommandLine.arguments
guard args.count == 3 else {
  fputs("usage: macos-wallpaper.swift check|status|apply /path\n", stderr)
  exit(2)
}
let mode = args[1]
guard ["check", "status", "apply"].contains(mode) else {
  fputs("unknown wallpaper mode\n", stderr)
  exit(2)
}
let path = args[2]
let url = URL(fileURLWithPath: path)
guard FileManager.default.fileExists(atPath: path) else {
  fputs("wallpaper file missing\n", stderr)
  exit(1)
}
guard let image = NSImage(contentsOf: url), image.isValid else {
  fputs("wallpaper file is not a readable image\n", stderr)
  exit(1)
}
if mode == "check" {
  print("wallpaper-image-ok")
  exit(0)
}
if NSScreen.screens.isEmpty {
  fputs("no displays found\n", stderr)
  exit(1)
}
if mode == "status" {
  var already = true
  for screen in NSScreen.screens {
    guard let current = NSWorkspace.shared.desktopImageURL(for: screen) else {
      already = false
      break
    }
    if current.path != url.path {
      already = false
      break
    }
  }
  if already {
    print("wallpaper-already-set")
  } else {
    print("wallpaper-differs")
  }
  exit(0)
}
var failed = false
for screen in NSScreen.screens {
  do {
    try NSWorkspace.shared.setDesktopImageURL(
      url,
      for: screen,
      options: [
        .imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue,
        .allowClipping: true,
      ]
    )
  } catch {
    fputs("unable to set wallpaper on \(screen.localizedName): \(error)\n", stderr)
    failed = true
  }
}
exit(failed ? 1 : 0)
