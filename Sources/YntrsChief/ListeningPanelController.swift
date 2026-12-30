import AppKit
import SwiftUI
import YntrsChiefCore

final class ListeningPanelModel: ObservableObject {
    @Published var status: String = L10n.panelListening
    @Published var hint: String = L10n.panelHint
    @Published var levels: [CGFloat] = Array(repeating: 0.12, count: 22)
    @Published var isError: Bool = false
    @Published var isListening: Bool = true
    @Published var replyText: String = ""
    @Published var showsCopy: Bool = false
    var onCopy: (() -> Void)?
}

final class ListeningPanelController {
    private var panel: NSPanel?
    private var applyingFrame = false
    private var moveObserver: NSObjectProtocol?
    let model = ListeningPanelModel()

    private enum Keys {
        static let originX = "panelOriginX"
        static let originY = "panelOriginY"
    }

    func showListening() {
        model.status = L10n.panelListening
        model.hint = L10n.panelHint
        model.levels = Array(repeating: 0.12, count: 22)
        model.isError = false
        model.isListening = true
        model.replyText = ""
        model.showsCopy = false
        ensurePanel()
        resizePanel()
        positionPanel()
        panel?.orderFrontRegardless()
    }

    func showNotice(_ status: String, isError: Bool = true) {
        model.status = status
        model.hint = ""
        model.isError = isError
        model.isListening = false
        model.replyText = ""
        model.showsCopy = false
        ensurePanel()
        resizePanel()
        positionPanel()
        panel?.orderFrontRegardless()
    }

    func update(status: String, isError: Bool = false, listening: Bool = false) {
        model.status = status
        model.isError = isError
        model.isListening = listening
        model.hint = listening ? L10n.panelHint : ""
        if listening {
            model.replyText = ""
            model.showsCopy = false
        }
        resizePanel()
        panel?.orderFrontRegardless()
    }

    func showCopyableReply(_ text: String) {
        model.status = L10n.panelCopyHint
        model.hint = ""
        model.isError = false
        model.isListening = false
        model.replyText = text
        model.showsCopy = true
        resizePanel()
        panel?.makeKeyAndOrderFront(nil)
    }

    func markCopied() {
        model.status = L10n.panelCopied
        model.showsCopy = false
        resizePanel()
    }

    func pushLevel(_ level: Float) {
        var next = model.levels
        next.removeFirst()
        let smoothed = (next.last ?? 0.12) * 0.35 + CGFloat(max(0.1, min(1, level))) * 0.65
        next.append(smoothed)
        model.levels = next
    }

    func hide() {
        panel?.orderOut(nil)
    }

    private func ensurePanel() {
        if panel != nil { return }
        let panel = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: 368, height: 64),
            styleMask: [.nonactivatingPanel, .fullSizeContentView, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.contentView = NSHostingView(rootView: ListeningPanelView(model: model))
        moveObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification,
            object: panel,
            queue: .main
        ) { [weak self] _ in
            self?.savePositionIfUserMoved()
        }
        self.panel = panel
    }

    private func resizePanel() {
        guard let panel else { return }
        let height: CGFloat = model.showsCopy || !model.replyText.isEmpty ? 108 : 64
        var frame = panel.frame
        let delta = height - frame.height
        frame.size = NSSize(width: 368, height: height)
        frame.origin.y -= delta
        applyingFrame = true
        panel.setFrame(frame, display: true)
        applyingFrame = false
    }

    private func positionPanel() {
        guard let panel else { return }
        let size = panel.frame.size
        let fallback = defaultOrigin(for: size)
        let savedX = UserDefaults.standard.object(forKey: Keys.originX) as? Double
        let savedY = UserDefaults.standard.object(forKey: Keys.originY) as? Double
        let screens = NSScreen.screens.map { screen -> (x: Double, y: Double, width: Double, height: Double) in
            let frame = screen.visibleFrame
            return (Double(frame.origin.x), Double(frame.origin.y), Double(frame.size.width), Double(frame.size.height))
        }
        let origin = PanelPlacement.restoredOrigin(
            savedX: savedX,
            savedY: savedY,
            width: Double(size.width),
            height: Double(size.height),
            screens: screens,
            fallbackX: Double(fallback.x),
            fallbackY: Double(fallback.y)
        )
        applyingFrame = true
        panel.setFrameOrigin(NSPoint(x: origin.x, y: origin.y))
        applyingFrame = false
    }

    private func defaultOrigin(for size: NSSize) -> NSPoint {
        let screen = NSScreen.main ?? NSScreen.screens.first
        let frame = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 800, height: 600)
        return NSPoint(x: frame.midX - size.width / 2, y: frame.minY + 64)
    }

    private func savePositionIfUserMoved() {
        guard !applyingFrame, let panel, panel.isVisible else { return }
        UserDefaults.standard.set(Double(panel.frame.origin.x), forKey: Keys.originX)
        UserDefaults.standard.set(Double(panel.frame.origin.y), forKey: Keys.originY)
    }
}

private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private struct ListeningPanelView: View {
    @ObservedObject var model: ListeningPanelModel

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Circle()
                    .fill(model.isError ? Color.red : (model.isListening ? Color.red.opacity(0.9) : Color.accentColor))
                    .frame(width: 7, height: 7)
                    .shadow(color: model.isListening ? Color.red.opacity(0.45) : .clear, radius: 4)
                Text(model.status)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(model.isError ? Color.red : Color.primary)
                    .lineLimit(2)
                Spacer(minLength: 6)
                if model.isListening && !model.isError {
                    WaveformView(levels: model.levels, active: true)
                        .frame(width: 132, height: 28)
                }
            }

            if !model.hint.isEmpty {
                Text(model.hint)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }

            if model.showsCopy || !model.replyText.isEmpty {
                HStack(alignment: .top, spacing: 8) {
                    Text(model.replyText)
                        .font(.system(size: 12))
                        .textSelection(.enabled)
                        .lineLimit(3)
                    Spacer(minLength: 8)
                    if model.showsCopy {
                        Button(L10n.panelCopy) {
                            model.onCopy?()
                        }
                        .keyboardShortcut(.defaultAction)
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(width: 368, height: model.showsCopy || !model.replyText.isEmpty ? 108 : 64, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        )
    }
}

private struct WaveformView: View {
    var levels: [CGFloat]
    var active: Bool

    var body: some View {
        Canvas { context, size in
            let count = max(levels.count, 1)
            let spacing: CGFloat = 2.4
            let barWidth = max(2.2, (size.width - spacing * CGFloat(count - 1)) / CGFloat(count))
            let midY = size.height / 2
            for (index, level) in levels.enumerated() {
                let x = CGFloat(index) * (barWidth + spacing)
                let height = barHeight(level, maxHeight: size.height - 2)
                let rect = CGRect(x: x, y: midY - height / 2, width: barWidth, height: height)
                let path = Path(roundedRect: rect, cornerRadius: barWidth / 2)
                context.fill(path, with: .color(barColor(index: index, level: level)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeOut(duration: 0.07), value: levels)
        .opacity(active ? 1 : 0.45)
    }

    private func barHeight(_ level: CGFloat, maxHeight: CGFloat) -> CGFloat {
        let shaped = pow(max(0.08, min(1, level)), 0.72)
        return max(3.5, maxHeight * shaped)
    }

    private func barColor(index: Int, level: CGFloat) -> Color {
        guard active else { return Color.secondary.opacity(0.4) }
        let mid = CGFloat(max(levels.count - 1, 1)) / 2
        let distance = abs(CGFloat(index) - mid) / max(mid, 1)
        let glow = 0.55 + 0.45 * (1 - distance) * max(level, 0.25)
        return Color(red: 0.95, green: 0.32, blue: 0.28).opacity(glow)
    }
}
