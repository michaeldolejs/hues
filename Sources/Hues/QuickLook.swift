import AppKit
import Quartz

/// Minimal Quick Look wrapper — space bar preview with Finder-like arrow navigation.
@MainActor
final class QuickLookController: NSObject, @preconcurrency QLPreviewPanelDataSource, @preconcurrency QLPreviewPanelDelegate {
    static let shared = QuickLookController()
    private var url: URL?

    /// Called when the user presses arrow keys while the panel is open (dx, dy).
    var onArrow: ((Int, Int) -> Void)?

    func toggle(url: URL) {
        self.url = url
        guard let panel = QLPreviewPanel.shared() else { return }
        if panel.isVisible, panel.dataSource === self {
            panel.orderOut(nil)
        } else {
            panel.dataSource = self
            panel.delegate = self
            panel.makeKeyAndOrderFront(nil)
        }
    }

    func show(url: URL) {
        self.url = url
        guard let panel = QLPreviewPanel.shared() else { return }
        panel.dataSource = self
        panel.delegate = self
        if panel.isVisible {
            panel.reloadData()
        } else {
            panel.makeKeyAndOrderFront(nil)
        }
    }

    /// Swap the previewed file if the panel is currently open (selection moved in the grid).
    func updateIfVisible(url: URL) {
        guard QLPreviewPanel.sharedPreviewPanelExists(),
              let panel = QLPreviewPanel.shared(),
              panel.isVisible, panel.dataSource === self,
              self.url != url else { return }
        self.url = url
        panel.reloadData()
    }

    // MARK: - QLPreviewPanelDataSource

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { url == nil ? 0 : 1 }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        url! as NSURL
    }

    // MARK: - QLPreviewPanelDelegate

    func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        guard event.type == .keyDown else { return false }
        switch event.keyCode {
        case 123: onArrow?(-1, 0); return true // left
        case 124: onArrow?(1, 0); return true  // right
        case 125: onArrow?(0, 1); return true  // down
        case 126: onArrow?(0, -1); return true // up
        default: return false
        }
    }
}
