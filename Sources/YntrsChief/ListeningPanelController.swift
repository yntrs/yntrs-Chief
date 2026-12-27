import AppKit
import SwiftUI

final class ListeningPanelModel: ObservableObject {
    @Published var status: String = L10n.panelListening
    @Published var hint: String = L10n.panelHint
    @Published var usageLines: [String] = [L10n.panelUsageLoading]
    @Published var levels: [CGFloat] = Array(repeating: 0.08, count: 24)
    @Published var isError: Bool = false
    @Published var isListening: Bool = true
}

final class ListeningPanelController {
    private var panel: NSPanel?
    let model = ListeningPanelModel()

    func showListening() {
        model.status = L10n.panelListening
        model.hint = L10n.panelHint
        model.usageLines = [L10n.panelUsageLoading]
        model.levels = Array(repeating: 0.08, count: 24)
        model.isError = false
        model.isListening = true
        ensurePanel()
        positionPanel()
        panel?.orderFrontRegardless()
    }

    func update(status: String, isError: Bool = false, listening: Bool = false) {
        model.status = status
        model.isError = isError
        model.isListening = listening
        if !listening {
            model.hint = ""
        }
        panel?.orderFrontRegardless()
    }

    func updateUsage(_ lines: [String]) {
        model.usageLines = lines
    }

    func pushLevel(_ level: Float) {
        var next = model.levels
        next.removeFirst()
        next.append(CGFloat(max(0.08, min(1, level))))
        model.levels = next
    }

    func hide() {
        panel?.orderOut(nil)
    }

    private func ensurePanel() {
        if panel != nil { return }
        let panel = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 196),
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
        self.panel = panel
    }

    private func positionPanel() {
        guard let panel, let screen = NSScreen.main else { return }
        let frame = screen.visibleFrame
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: frame.midX - size.width / 2, y: frame.minY + 88))
    }
}

private final class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private struct ListeningPanelView: View {
    @ObservedObject var model: ListeningPanelModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(L10n.appName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Circle()
                    .fill(model.isError ? Color.red : (model.isListening ? Color.red : Color.accentColor))
                    .frame(width: 9, height: 9)
                Text(model.status)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(model.isError ? Color.red : Color.primary)
                    .lineLimit(3)
                Spacer()
            }

            WaveformView(levels: model.levels, active: model.isListening && !model.isError)
                .frame(height: 54)

            if !model.hint.isEmpty {
                Text(model.hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(model.usageLines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
        }
        .padding(16)
        .frame(width: 340, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}

private struct WaveformView: View {
    var levels: [CGFloat]
    var active: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 3) {
            ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(active ? Color.accentColor : Color.secondary.opacity(0.45))
                    .frame(width: 8, height: max(6, 50 * level))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.linear(duration: 0.05), value: levels)
    }
}
