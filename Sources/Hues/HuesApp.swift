import SwiftUI
import AppKit

@main
struct HuesApp: App {
    init() {
        Self.runAnalyzeCLIIfRequested()
        // Needed when launched as a bare binary (swift run) so the window comes to front.
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate(ignoringOtherApps: true)
        SelfUpdate.check(sharedBuild: "Hues/build")
        ReleaseCheck.start()
    }

    var body: some Scene {
        WindowGroup(id: "main") {
            RootView()
        }
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(after: .newItem) {
                NewTabCommand()
            }
        }
    }

    /// `Hues --analyze <file>…` prints color bins per file and exits — used for tuning the classifier.
    private static func runAnalyzeCLIIfRequested() {
        let args = CommandLine.arguments
        guard args.count >= 3, args[1] == "--analyze" else { return }
        let sem = DispatchSemaphore(value: 0)
        Task.detached {
            for path in args.dropFirst(2) {
                let url = URL(fileURLWithPath: path)
                if let image = try? await Thumbnailer.generate(for: url) {
                    let analysis = ColorAnalyzer.analyze(image)
                    let bins = analysis.weights
                        .sorted { $0.value > $1.value }
                        .map { String(format: "%@ %.0f%%", $0.key, $0.value * 100) }
                        .joined(separator: ", ")
                    print("\(url.lastPathComponent): \(analysis.dominantHex) — \(bins)")
                    if let vision = VisionAnalyzer.analyze(fileURL: url, isVideo: false, thumbURL: url) {
                        let snippet = vision.text.prefix(80)
                        print(String(format: "  text %.0f%%, faces %d — \"%@\"",
                                     vision.textCoverage * 100, vision.faceCount, String(snippet)))
                    }
                } else {
                    print("\(url.lastPathComponent): thumbnail FAILED")
                }
            }
            sem.signal()
        }
        sem.wait()
        exit(0)
    }
}

/// Tracks which folders are open across all windows so tabs can be restored
/// after quitting even when macOS doesn't restore the windows itself.
@MainActor
final class AppState {
    static let shared = AppState()
    private var pending: [String]
    private var open: [UUID: String] = [:]

    private init() {
        pending = UserDefaults.standard.stringArray(forKey: "openFolders") ?? []
    }

    var hasPending: Bool { !pending.isEmpty }

    /// Returns the folder this new window should show: its own restored path
    /// (removing it from the pending list to avoid duplicates) or the next pending one.
    func claimFolder(restored: String) -> String? {
        if !restored.isEmpty {
            pending.removeAll { $0 == restored }
            return restored
        }
        return pending.isEmpty ? nil : pending.removeFirst()
    }

    func register(_ id: UUID, folder: String?) {
        open[id] = folder ?? ""
        persist()
    }

    func unregister(_ id: UUID) {
        open[id] = nil
        persist()
    }

    private func persist() {
        UserDefaults.standard.set(open.values.filter { !$0.isEmpty }, forKey: "openFolders")
    }
}

/// One instance per window/tab — each tab has its own folder, remembered across launches.
struct RootView: View {
    @StateObject private var library = LibraryModel()
    @SceneStorage("folderPath") private var folderPath = ""
    @State private var sceneID = UUID()
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        ContentView()
            .environmentObject(library)
            .onAppear {
                configurePreferredTabbing()
                let folder = AppState.shared.claimFolder(restored: folderPath)
                library.load(folderPath: folder)
                AppState.shared.register(sceneID, folder: library.folderURL?.path)
                // reopen a tab for each remaining folder from the last session (chained)
                if AppState.shared.hasPending {
                    DispatchQueue.main.async { openWindow(id: "main") }
                }
            }
            .onChange(of: library.folderURL) { _, url in
                folderPath = url?.path ?? ""
                AppState.shared.register(sceneID, folder: url?.path)
            }
            .onDisappear {
                AppState.shared.unregister(sceneID)
            }
    }

    /// New windows open as tabs and the tab bar is shown by default.
    private func configurePreferredTabbing() {
        DispatchQueue.main.async {
            for window in NSApp.windows where window.tabbingMode != .preferred {
                window.tabbingMode = .preferred
            }
        }
    }
}

private struct NewTabCommand: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("New Tab") { openWindow(id: "main") }
            .keyboardShortcut("t", modifiers: .command)
    }
}
