import AppKit

final class OverlayView: NSView {
    private let layout: Silakka54Layout
    private let keymap: Silakka54FallbackKeymap
    private var liveLayerLabels: [Int: [String]] = [:] {
        didSet { needsDisplay = true }
    }
    private var pressedKeys: Set<MatrixPosition> = [] {
        didSet { needsDisplay = true }
    }

    private var layerIndex: Int = 0 {
        didSet { needsDisplay = true }
    }

    private let unit: CGFloat = 39
    private let padding: CGFloat = 10
    private let keyCornerRadius: CGFloat = 6

    init(layout: Silakka54Layout, keymap: Silakka54FallbackKeymap) {
        self.layout = layout
        self.keymap = keymap

        let frame = layout.boundingRect(unit: unit, padding: padding)
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = false
    }

    required init?(coder: NSCoder) {
        return nil
    }

    var initialFrame: CGRect {
        frame.offsetBy(dx: 40, dy: 80)
    }

    func setLayerIndex(_ index: Int) {
        layerIndex = index
    }

    func setLiveLayerLabels(_ labels: [Int: [String]]) {
        liveLayerLabels = labels
    }

    func setPressedKeys(_ keys: Set<MatrixPosition>) {
        pressedKeys = keys
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill()

        let backgroundPath = NSBezierPath(roundedRect: bounds, xRadius: 10, yRadius: 10)
        NSColor(calibratedWhite: 0.05, alpha: 0.70).setFill()
        backgroundPath.fill()

        drawLayerLabel()

        let labels = liveLayerLabels[layerIndex] ?? keymap.labelsForLayerIndex(layerIndex)
        let maxY = layout.maxY
        for (idx, key) in layout.keys.enumerated() {
            let rect = key.rect(unit: unit, padding: padding, maxY: maxY)
            let isPressed = {
                guard let row = key.matrixRow, let col = key.matrixCol else { return false }
                return pressedKeys.contains(MatrixPosition(row: row, col: col))
            }()
            drawKey(rect: rect, label: idx < labels.count ? labels[idx] : "", isPressed: isPressed)
        }
    }

    private func drawLayerLabel() {
        let name = keymap.layerName(for: layerIndex)
        let text = "Layer: \(name)"

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 14, weight: .semibold),
            .foregroundColor: NSColor(calibratedWhite: 1.0, alpha: 0.9),
        ]

        let textRect = CGRect(x: padding, y: bounds.height - padding - 16, width: bounds.width - 2 * padding, height: 16)
        (text as NSString).draw(in: textRect, withAttributes: attrs)
    }

    private func drawKey(rect: CGRect, label: String, isPressed: Bool) {
        let path = NSBezierPath(roundedRect: rect, xRadius: keyCornerRadius, yRadius: keyCornerRadius)

        if isPressed {
            NSColor(calibratedRed: 0.97, green: 0.58, blue: 0.22, alpha: 0.95).setFill()
        } else {
            NSColor(calibratedWhite: 0.15, alpha: 0.80).setFill()
        }
        path.fill()

        if isPressed {
            NSColor(calibratedRed: 1.0, green: 0.83, blue: 0.65, alpha: 0.95).setStroke()
        } else {
            NSColor(calibratedWhite: 1.0, alpha: 0.20).setStroke()
        }
        path.lineWidth = 1
        path.stroke()

        guard !label.isEmpty else { return }

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .medium),
            .foregroundColor: isPressed
                ? NSColor(calibratedWhite: 0.06, alpha: 0.95)
                : NSColor(calibratedWhite: 1.0, alpha: 0.95),
            .paragraphStyle: {
                let p = NSMutableParagraphStyle()
                p.alignment = .center
                p.lineBreakMode = .byTruncatingMiddle
                return p
            }(),
        ]

        let inset = rect.insetBy(dx: 2, dy: 5)
        (label as NSString).draw(in: inset, withAttributes: attrs)
    }
}
