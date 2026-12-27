import AppKit
import SwiftUI

final class ListeningPanelModel: ObservableObject {
    @Published var status: String = L10n.panelListening
    @Published var usageLines: [String] = [L10n.panelUsageLoading]
    @Published var showsStop: Bool = true
    @Published var isError: Bool = false
}

final class ListeningPanelController {
    private var panel: NSPanel?
    let model = ListeningPanelModel()
    var onStop: (() -> Void)?
    var onCancel: (() -> Void)?

    func show() {
        model.status = L10n.panelListening
        model.usageLines = [L10n.panelUsageLoading]
        model.showsStop = true
        model.isError = false

        if panel == nil {
            let panel = NSPanel(
                contentRect: NSRect(x: 0, y: 0, width: 320, height: 168),
                styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            panel.titleVisibility = .hidden
            panel.titlebarAppearsTransparent = true
            panel.isFloatingPanel = true
            panel.level = .statusBar
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
            panel.isMovableByWindowBackground = true
            panel.hidesOnDeactivate = false
            panel.becomesKeyOnlyIfNeeded = true
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = true

            let root = ListeningPanelView(
                model: model,
                onStop: { [weak self] in self?.onStop?() },
                onCancel: { [weak self] in self?.onCancel?() }
            )
            panel.contentView = NSHostingView(rootView: root)
            self.panel = panel
        }

        positionPanel()
        panel?.orderFrontRegardless()
    }

    func update(status: String, isError: Bool = false, showsStop: Bool = false) {
        model.status = status
        model.isError = isError
        model.showsStop = showsStop
        panel?.orderFrontRegardless()
    }

    func updateUsage(_ lines: [String]) {
        model.usageLines = lines
    }

    func hide() {
        panel?.orderOut(nil)
    }

    private func positionPanel() {
        guard let panel, let screen = NSScreen.main else { return }
        let frame = screen.visibleFrame
        let size = panel.frame.size
        let origin = NSPoint(
            x: frame.midX - size.width / 2,
            y: frame.minY + 80
        )
        panel.setFrameOrigin(origin)
    }
}

private struct ListeningPanelView: View {
    @ObservedObject var model: ListeningPanelModel
    var onStop: () -> Void
    var onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle()
                    .fill(model.isError ? Color.red : Color.red.opacity(0.9))
                    .frame(width: 10, height: 10)
                Text(model.status)
                    .font(.headline)
                    .foregroundStyle(model.isError ? Color.red : Color.primary)
                Spacer()
            }

            if model.showsStop {
                Text(L10n.panelStopHint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: 2) {
                ForEach(Array(model.usageLines.enumerated()), id: \.offset) { _, line in
                    Text(line)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            HStack {
                Spacer()
                Button(L10n.panelCancel, action: onCancel)
                if model.showsStop {
                    Button(L10n.panelStop, action: onStop)
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(14)
        .frame(width: 320, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
