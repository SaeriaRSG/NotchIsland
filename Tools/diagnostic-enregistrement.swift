// Liste les fenêtres liées à la capture d'écran (à lancer PENDANT un enregistrement).
import AppKit
import CoreGraphics

let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
for window in windows {
    let pid = window[kCGWindowOwnerPID as String] as? Int32 ?? 0
    let bundle = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? "?"
    let lower = bundle.lowercased()
    guard lower.contains("screencapture") || lower.contains("controlcenter") || lower.contains("quicktime")
            || lower.contains("systemuiserver") else { continue }
    let owner = window[kCGWindowOwnerName as String] as? String ?? ""
    let layer = window[kCGWindowLayer as String] as? Int ?? 0
    let bounds = window[kCGWindowBounds as String] as? [String: Any] ?? [:]
    print(bundle, "|", owner, "| niveau", layer, "|", bounds["X"] ?? "", bounds["Y"] ?? "", bounds["Width"] ?? "", bounds["Height"] ?? "")
}
