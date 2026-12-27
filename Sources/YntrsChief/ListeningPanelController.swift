import AppKit
import SwiftUI

final class ListeningPanelModel: ObservableObject {
    @Published var status: String = L10n.panelListening
    @Published var hint: String = L10n.panelHint
    @Published var usageLines: [String] = [L10n.panelUsageLoading]
    @Published var levels: [CGFloat] = Array(repeating: 0.08, count: 28)
    @Published var isError: Bool = false
    @Published var isListening: Bool = true
    @Published var replyText: String = ""
    @Published var showsCopy: Bool = false
    var onCopy: (() -> Void)?
}

final class ListeningPanelController {
    private var panel: NSPanel?
    let model = ListeningPanelModel()

    func showListening() {
        model.status = L10n.panelListening
        model.hint = L10n.panelHint
        model.levels = Array(repeating: 0.08, count: 28)
        model.isError = false
        model.isListening = true
        model.replyText = ""
        model.showsCopy = false
        if model.usageLines.isEmpty {
            model.usageLines = [L10n.panelUsageLoading]
        }
        ensurePanel()
        resizePanel()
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
        if listening {
            model.replyText = ""
            model.showsCopy = false
        }
        resizePanel()
        panel?.orderFrontRegardless()
    }

    func updateUsage(_ lines: [String]) {
        model.usageLines = lines
        resizePanel()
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
        next.append(CGFloat(max(0.08, min(1, level))))
        model.levels = next
    }

    func hide() {
        panel?.orderOut(nil)
    }

    private func ensurePanel() {
        if panel != nil { return }
        let panel = KeyablePanel(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 92),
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

    private func resizePanel() {
        guard let panel else { return }
        let height: CGFloat = model.showsCopy || !model.replyText.isEmpty ? 128 : 92
        var frame = panel.frame
        let delta = height - frame.height
        frame.size = NSSize(width: 520, height: height)
        frame.origin.y -= delta
        panel.setFrame(frame, display: true)
    }

    private func positionPanel() {
        guard let panel, let screen = NSScreen.main else { return }
        let frame = screen.visibleFrame
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: frame.midX - size.width / 2, y: frame.minY + 72))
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
                    .fill(model.isError ? Color.red : (model.isListening ? Color.red : Color.accentColor))
                    .frame(width: 8, height: 8)
                Text(model.status)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(model.isError ? Color.red : Color.primary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                WaveformView(levels: model.levels, active: model.isListening && !model.isError)
                    .frame(width: 150, height: 26)
            }

            HStack(spacing: 10) {
                if !model.hint.isEmpty {
                    Text(model.hint)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if let usage = model.usageLines.first, !usage.isEmpty {
                    Text(usage)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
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
        .frame(width: 520, height: model.showsCopy || !model.replyText.isEmpty ? 128 : 92, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}

private struct WaveformView: View {
    var levels: [CGFloat]
    var active: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 2) {
            ForEach(Array(levels.enumerated()), id: \.offset) { _, level in
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(active ? Color.accentColor : Color.secondary.opacity(0.45))
                    .frame(width: 4, height: max(4, 24 * level))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.linear(duration: 0.05), value: levels)
    }
}
