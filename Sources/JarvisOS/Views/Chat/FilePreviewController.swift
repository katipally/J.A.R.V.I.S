import AppKit
@preconcurrency import Quartz

/// Manages Quick Look file preview using the native macOS QLPreviewPanel.
@MainActor
final class FilePreviewController: NSObject, QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    
    static let shared = FilePreviewController()
    
    private var previewURLs: [URL] = []
    private var currentIndex: Int = 0
    
    /// Show Quick Look preview for the given file URLs.
    func preview(urls: [URL], startingAt index: Int = 0) {
        self.previewURLs = urls
        self.currentIndex = index
        
        if let panel = QLPreviewPanel.shared() {
            if panel.isVisible {
                panel.reloadData()
            } else {
                panel.dataSource = self
                panel.delegate = self
                panel.currentPreviewItemIndex = index
                panel.makeKeyAndOrderFront(nil)
            }
        }
    }
    
    /// Preview a single file.
    func preview(url: URL) {
        preview(urls: [url], startingAt: 0)
    }
    
    // MARK: - QLPreviewPanelDataSource
    
    nonisolated func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int {
        MainActor.assumeIsolated { previewURLs.count }
    }
    
    nonisolated func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! {
        MainActor.assumeIsolated { previewURLs[index] as QLPreviewItem }
    }
    
    // MARK: - QLPreviewPanelDelegate
    
    nonisolated func previewPanel(_ panel: QLPreviewPanel!, handle event: NSEvent!) -> Bool {
        return false
    }
}
