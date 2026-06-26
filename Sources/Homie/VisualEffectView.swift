import SwiftUI

/// Proper macOS translucency (vibrancy) for the expanded panel background.
/// `alpha` controls how see-through the backdrop is (text sits on top, unaffected).
struct VisualEffect: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var alpha: CGFloat = 0.6

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = material
        v.blendingMode = .behindWindow
        v.state = .active
        v.alphaValue = alpha
        return v
    }

    func updateNSView(_ v: NSVisualEffectView, context: Context) {
        v.material = material
        v.alphaValue = alpha
    }
}
