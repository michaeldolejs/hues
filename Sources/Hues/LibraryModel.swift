import Foundation
import SwiftUI
import AppKit
import CryptoKit
import ImageIO

@MainActor
final class LibraryModel: ObservableObject {

    nonisolated static let filterThreshold = 0.20

    nonisolated static let imageExtensions: Set<String> = [
        "jpg", "jpeg", "png", "gif", "webp", "heic", "heif", "tiff", "tif", "bmp", "avif", "jp2"
    ]
    nonisolated static let videoExtensions: Set<String> = ["mp4", "mov", "m4v", "webm", "avi", "mkv"]

    /// Max deltaE (CIE76) for a custom-color match.
    nonisolated static let customColorTolerance = 25.0

    @Published var folderURL: URL?
    @Published var records: [ImageRecord] = []
    @Published var selectedBin: ColorBin?
    @Published var customColor: (r: Double, g: Double, b: Double)?
    @Published var customHex: String = ""
    @Published var sortKey: SortKey = .dateAdded {
        didSet { sortAscending = sortKey.defaultAscending }
    }
    @Published var sortAscending = SortKey.dateAdded.defaultAscending
    @Published var kindFilter: KindFilter = .all
    @Published var orientationFilter: OrientationFilter = .all
    @Published var chromaFilter: ChromaFilter = .all
    @Published var textFilter: TextFilter = .all
    @Published var peopleFilter: PeopleFilter = .all
    @Published var searchText = ""

    var hasTypeFilters: Bool {
        kindFilter != .all || orientationFilter != .all || chromaFilter != .all
            || textFilter != .all || peopleFilter != .all
    }

    func resetTypeFilters() {
        kindFilter = .all
        orientationFilter = .all
        chromaFilter = .all
        textFilter = .all
        peopleFilter = .all
    }
    @Published var selectedPath: String? {
        didSet {
            if let selectedPath {
                QuickLookController.shared.updateIfVisible(url: URL(fileURLWithPath: selectedPath))
            }
        }
    }
    /// Current number of grid columns, kept in sync by the view for up/down arrow navigation.
    var gridColumns = 1
    @Published var thumbSize: Double = 200
    @Published var isIndexing = false
    @Published var progressDone = 0
    @Published var progressTotal = 0

    private var watcher: FolderWatcher?
    private var rescanQueuedWhileIndexing = false

    nonisolated private let appSupportDir: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Hues", isDirectory: true)
    }()
    nonisolated private var legacyIndexFile: URL { appSupportDir.appendingPathComponent("index.json") }
    nonisolated private var thumbsDir: URL { appSupportDir.appendingPathComponent("thumbs", isDirectory: true) }

    /// Each folder gets its own index file so multiple tabs don't overwrite each other.
    nonisolated private func indexFile(forFolder path: String) -> URL {
        let hash = SHA256.hash(data: Data(path.utf8))
            .map { String(format: "%02x", $0) }.joined().prefix(16)
        return appSupportDir.appendingPathComponent("index-\(hash).json")
    }

    var recentFolders: [String] {
        UserDefaults.standard.stringArray(forKey: "recentFolders") ?? []
    }

    private func addRecentFolder(_ path: String) {
        var list = recentFolders.filter { $0 != path }
        list.insert(path, at: 0)
        UserDefaults.standard.set(Array(list.prefix(6)), forKey: "recentFolders")
    }

    /// Records passing the kind/orientation/color-type/text/people/search filters, before color filtering.
    private var baseRecords: [ImageRecord] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        guard hasTypeFilters || !query.isEmpty else { return records }
        return records.filter { record in
            switch kindFilter {
            case .images: if record.isVideo { return false }
            case .videos: if !record.isVideo { return false }
            case .all: break
            }
            guard record.matchesOrientation(orientationFilter) else { return false }
            switch chromaFilter {
            case .colorful: if record.isMono { return false }
            case .mono: if !record.isMono { return false }
            case .all: break
            }
            guard record.matchesText(textFilter),
                  record.matchesPeople(peopleFilter) else { return false }
            if !query.isEmpty {
                let haystack = (record.fileName + " " + (record.ocrText ?? ""))
                    .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
                guard haystack.contains(query) else { return false }
            }
            return true
        }
    }

    var filteredRecords: [ImageRecord] {
        let base = baseRecords
        if let custom = customColor {
            // custom color filter always sorts by match closeness
            let target = ColorAnalyzer.lab(r: custom.r, g: custom.g, b: custom.b)
            return base
                .compactMap { record -> (ImageRecord, Double)? in
                    guard let d = record.minDistance(toLab: target),
                          d <= Self.customColorTolerance else { return nil }
                    return (record, d)
                }
                .sorted { $0.1 < $1.1 }
                .map(\.0)
        }
        if let bin = selectedBin {
            // bin filter sorts by that color's share — strongest matches first
            return base
                .filter { $0.matches(bin) }
                .sorted {
                    let x = $0.weights[bin.rawValue] ?? 0
                    let y = $1.weights[bin.rawValue] ?? 0
                    if x == y { return $0.mtime > $1.mtime }
                    return x > y
                }
        }
        return sortRecords(base)
    }

    private func sortRecords(_ recs: [ImageRecord]) -> [ImageRecord] {
        let asc = sortAscending
        func by<T: Comparable>(_ key: @escaping (ImageRecord) -> T) -> (ImageRecord, ImageRecord) -> Bool {
            { a, b in
                let x = key(a), y = key(b)
                if x == y { return a.mtime > b.mtime }
                return asc ? x < y : x > y
            }
        }
        switch sortKey {
        case .dateAdded: return recs.sorted(by: by { $0.added ?? $0.mtime })
        case .dateModified: return recs.sorted(by: by { $0.mtime })
        case .fileSize: return recs.sorted(by: by { $0.fileSize ?? 0 })
        case .color: return recs.sorted(by: by { ColorAnalyzer.hueKey(hex: $0.dominantHex) })
        }
    }

    /// Moves the file to Trash (recoverable) and drops it from the index immediately.
    func moveToTrash(_ record: ImageRecord) {
        do {
            try FileManager.default.trashItem(at: record.url, resultingItemURL: nil)
            records.removeAll { $0.path == record.path }
            if selectedPath == record.path { selectedPath = nil }
            saveIndex()
        } catch {
            NSSound.beep()
        }
    }

    /// Renames the file in place; the folder watcher picks up the new name and reindexes it.
    func rename(_ record: ImageRecord, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed != record.fileName else { return }
        let dest = record.url.deletingLastPathComponent().appendingPathComponent(trimmed)
        do {
            try FileManager.default.moveItem(at: record.url, to: dest)
            records.removeAll { $0.path == record.path }
            saveIndex()
            Task { await rescan() }
        } catch {
            NSSound.beep()
        }
    }

    /// Trashes the selected file and moves selection to the next item, Finder-style.
    func trashSelected() {
        guard let path = selectedPath,
              let record = records.first(where: { $0.path == path }) else { return }
        let index = filteredRecords.firstIndex { $0.path == path }
        moveToTrash(record)
        if let index {
            let remaining = filteredRecords
            guard !remaining.isEmpty else { return }
            selectedPath = remaining[min(index, remaining.count - 1)].path
        }
    }

    /// Finder-like arrow navigation over the currently filtered grid.
    func moveSelection(dx: Int, dy: Int) {
        let recs = filteredRecords
        guard !recs.isEmpty else { return }
        guard let current = recs.firstIndex(where: { $0.path == selectedPath }) else {
            selectedPath = recs[0].path
            return
        }
        let idx = max(0, min(recs.count - 1, current + dx + dy * gridColumns))
        selectedPath = recs[idx].path
    }

    // MARK: - Custom color filter

    func selectBin(_ bin: ColorBin?) {
        customColor = nil
        customHex = ""
        selectedBin = bin
    }

    func setCustomColor(r: Double, g: Double, b: Double) {
        selectedBin = nil
        customColor = (r, g, b)
        customHex = String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }

    func applyCustomHex() {
        guard let rgb = ColorAnalyzer.parseHex(customHex) else { return }
        setCustomColor(r: rgb.r, g: rgb.g, b: rgb.b)
    }

    func clearCustomColor() {
        customColor = nil
        customHex = ""
    }

    func count(for bin: ColorBin) -> Int {
        baseRecords.reduce(0) { $0 + ($1.matches(bin) ? 1 : 0) }
    }

    // MARK: - Setup

    /// Loads a folder for this window/tab. Pass nil to attempt one-time adoption
    /// of the legacy single-folder index (first launch after the tabs update).
    func load(folderPath: String?) {
        try? FileManager.default.createDirectory(at: thumbsDir, withIntermediateDirectories: true)

        var target = folderPath
        var legacyRecords: [ImageRecord]?
        if target == nil || target!.isEmpty {
            let defaults = UserDefaults.standard
            if !defaults.bool(forKey: "legacyIndexMigrated"),
               let data = try? Data(contentsOf: legacyIndexFile),
               let index = try? JSONDecoder().decode(LibraryIndex.self, from: data) {
                defaults.set(true, forKey: "legacyIndexMigrated")
                target = index.folderPath
                legacyRecords = index.records
            }
        }

        guard let target, !target.isEmpty,
              FileManager.default.fileExists(atPath: target) else { return }

        folderURL = URL(fileURLWithPath: target)
        if let data = try? Data(contentsOf: indexFile(forFolder: target)),
           let index = try? JSONDecoder().decode(LibraryIndex.self, from: data) {
            records = index.records.sorted { $0.mtime > $1.mtime }
        } else if let legacyRecords {
            records = legacyRecords.sorted { $0.mtime > $1.mtime }
            saveIndex()
        } else {
            records = []
        }
        addRecentFolder(target)
        startWatching()
        Task {
            await migratePalettesIfNeeded()
            await rescan()
            #if !LITE
            await visionPass()
            #endif
        }
    }

    /// Background OCR + face detection for records that don't have it yet.
    /// Checkpoints often — OCR is the slowest pass and must survive quitting.
    func visionPass() async {
        guard folderURL != nil, !isIndexing else { return }
        let pending = records.filter { $0.textCoverage == nil }
        guard !pending.isEmpty else { return }
        isIndexing = true
        progressTotal = pending.count
        progressDone = 0
        defer { isIndexing = false }

        var updated: [String: ImageRecord] = [:]
        await withTaskGroup(of: ImageRecord.self) { group in
            var iterator = pending.makeIterator()
            var active = 0

            func addNext() {
                guard var record = iterator.next() else { return }
                let thumbURL = self.thumbURL(for: record.path)
                group.addTask(priority: .utility) {
                    if let vision = VisionAnalyzer.analyze(
                        fileURL: record.url, isVideo: record.isVideo, thumbURL: thumbURL
                    ) {
                        record.ocrText = vision.text
                        record.textCoverage = vision.textCoverage
                        record.faceCount = vision.faceCount
                    } else {
                        // mark as processed so it isn't retried forever
                        record.ocrText = ""
                        record.textCoverage = 0
                        record.faceCount = 0
                    }
                    return record
                }
                active += 1
            }

            for _ in 0..<4 { addNext() }
            while active > 0 {
                guard let record = await group.next() else { break }
                active -= 1
                updated[record.path] = record
                progressDone += 1
                if progressDone % 25 == 0 {
                    records = records.map { updated[$0.path] ?? $0 }
                    saveIndex()
                }
                addNext()
            }
        }

        records = records.map { updated[$0.path] ?? $0 }
        saveIndex()
    }

    /// Recomputes color data for records saved before palette support,
    /// using the already-cached thumbnails — no re-download, no re-thumbnailing.
    private func migratePalettesIfNeeded() async {
        let missing = records.filter { $0.palette == nil || $0.thumbW == nil }
        guard !missing.isEmpty, !isIndexing else { return }
        isIndexing = true
        progressTotal = missing.count
        progressDone = 0
        defer { isIndexing = false }

        var updated: [String: ImageRecord] = [:]
        await withTaskGroup(of: ImageRecord?.self) { group in
            var iterator = missing.makeIterator()
            var active = 0

            func addNext() {
                guard var record = iterator.next() else { return }
                let thumbURL = self.thumbURL(for: record.path)
                group.addTask(priority: .utility) {
                    guard let source = CGImageSourceCreateWithURL(thumbURL as CFURL, nil),
                          let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
                    else { return nil }
                    let analysis = ColorAnalyzer.analyze(image)
                    record.weights = analysis.weights
                    record.dominantHex = analysis.dominantHex
                    record.palette = analysis.palette
                    record.thumbW = image.width
                    record.thumbH = image.height
                    return record
                }
                active += 1
            }

            for _ in 0..<8 { addNext() }
            while active > 0 {
                guard let result = await group.next() else { break }
                active -= 1
                if let record = result { updated[record.path] = record }
                progressDone += 1
                if progressDone % 200 == 0 {
                    records = records.map { updated[$0.path] ?? $0 }
                    saveIndex()
                }
                addNext()
            }
        }

        guard !updated.isEmpty else { return }
        records = records.map { updated[$0.path] ?? $0 }
        saveIndex()
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.prompt = L("Use This Folder", "Použít tuto složku")
        panel.message = L("Choose the folder with your inspiration images. Hues only reads it — nothing is moved or changed.", "Vyberte složku s inspiračními obrázky. Hues ji jen čte — nic se nepřesouvá ani nemění.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        records = []
        selectedBin = nil
        clearCustomColor()
        selectedPath = nil
        load(folderPath: url.path)
    }

    private func startWatching() {
        guard let folderURL else { return }
        watcher = FolderWatcher(path: folderURL.path) { [weak self] in
            Task {
                await self?.rescan()
                #if !LITE
                await self?.visionPass()
                #endif
            }
        }
    }

    // MARK: - Indexing

    nonisolated func thumbURL(for path: String) -> URL {
        let hash = SHA256.hash(data: Data(path.utf8))
            .map { String(format: "%02x", $0) }.joined().prefix(40)
        return thumbsDir.appendingPathComponent("\(hash).jpg")
    }

    func rescan() async {
        guard let folderURL else { return }
        if isIndexing {
            rescanQueuedWhileIndexing = true
            return
        }
        isIndexing = true
        defer {
            isIndexing = false
            if rescanQueuedWhileIndexing {
                rescanQueuedWhileIndexing = false
                Task { await rescan() }
            }
        }

        // 1. enumerate files on disk
        let folderPath = folderURL.path
        let found: [FoundFile] = await Task.detached(priority: .utility) {
            Self.enumerateMediaFiles(in: folderPath)
        }.value

        // 2. diff against current index; backfill cheap filesystem metadata on kept records
        let existing = Dictionary(uniqueKeysWithValues: records.map { ($0.path, $0) })
        let foundByPath = Dictionary(uniqueKeysWithValues: found.map { ($0.path, $0) })
        let kept: [ImageRecord] = records.compactMap { record in
            guard let file = foundByPath[record.path] else { return nil }
            var record = record
            if record.added == nil { record.added = file.added }
            if record.fileSize == nil { record.fileSize = file.size }
            return record
        }
        let jobs = found.filter { file in
            guard let old = existing[file.path] else { return true }
            return abs(old.mtime - file.mtime) > 1
        }

        guard !jobs.isEmpty || kept != records else { return }

        progressTotal = jobs.count
        progressDone = 0

        // 3. process new/changed files with limited parallelism,
        //    checkpointing every 50 files so quitting mid-index loses almost nothing
        var updated: [String: ImageRecord] = [:]
        await withTaskGroup(of: ImageRecord?.self) { group in
            var iterator = jobs.makeIterator()
            var active = 0

            func addNext() {
                guard let job = iterator.next() else { return }
                let thumbURL = self.thumbURL(for: job.path)
                group.addTask(priority: .utility) {
                    await Self.process(file: job, thumbURL: thumbURL)
                }
                active += 1
            }

            for _ in 0..<6 { addNext() }
            while active > 0 {
                guard let result = await group.next() else { break }
                active -= 1
                if let record = result { updated[record.path] = record }
                progressDone += 1
                if progressDone % 50 == 0 {
                    mergeAndSave(kept: kept, updated: updated)
                }
                addNext()
            }
        }

        // 4. final merge + persist
        mergeAndSave(kept: kept, updated: updated)
    }

    private func mergeAndSave(kept: [ImageRecord], updated: [String: ImageRecord]) {
        var merged = kept.filter { updated[$0.path] == nil }
        merged.append(contentsOf: updated.values)
        merged.sort { $0.mtime > $1.mtime }
        records = merged
        saveIndex()
    }

    struct FoundFile: Sendable {
        var path: String
        var mtime: Double
        var added: Double?
        var size: Int?
        var isVideo: Bool
    }

    nonisolated private static func enumerateMediaFiles(in folderPath: String) -> [FoundFile] {
        var out: [FoundFile] = []
        let keys: [URLResourceKey] = [
            .contentModificationDateKey, .isRegularFileKey,
            .addedToDirectoryDateKey, .creationDateKey, .fileSizeKey
        ]
        guard let enumerator = FileManager.default.enumerator(
            at: URL(fileURLWithPath: folderPath),
            includingPropertiesForKeys: keys,
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else { return [] }
        for case let url as URL in enumerator {
            let ext = url.pathExtension.lowercased()
            let isImage = imageExtensions.contains(ext)
            let isVideo = videoExtensions.contains(ext)
            guard isImage || isVideo else { continue }
            guard let values = try? url.resourceValues(forKeys: Set(keys)),
                  values.isRegularFile == true else { continue }
            let added = values.addedToDirectoryDate ?? values.creationDate
            out.append(FoundFile(
                path: url.path,
                mtime: values.contentModificationDate?.timeIntervalSince1970 ?? 0,
                added: added?.timeIntervalSince1970,
                size: values.fileSize,
                isVideo: isVideo
            ))
        }
        return out
    }

    nonisolated private static func process(file: FoundFile, thumbURL: URL) async -> ImageRecord? {
        let url = URL(fileURLWithPath: file.path)
        guard let thumb = try? await Thumbnailer.generate(for: url) else { return nil }
        let analysis = ColorAnalyzer.analyze(thumb)
        try? Thumbnailer.saveJPEG(thumb, to: thumbURL)
        return ImageRecord(
            path: file.path, mtime: file.mtime, isVideo: file.isVideo,
            weights: analysis.weights, dominantHex: analysis.dominantHex,
            palette: analysis.palette,
            added: file.added, fileSize: file.size,
            thumbW: thumb.width, thumbH: thumb.height
        )
    }

    private func saveIndex() {
        guard let folderURL else { return }
        let index = LibraryIndex(folderPath: folderURL.path, records: records)
        if let data = try? JSONEncoder().encode(index) {
            try? data.write(to: indexFile(forFolder: folderURL.path), options: .atomic)
        }
    }
}
