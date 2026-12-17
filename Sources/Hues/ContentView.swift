import SwiftUI
import AppKit

struct ContentView: View {
    @EnvironmentObject var library: LibraryModel
    @FocusState private var gridFocused: Bool
    @State private var zoomBaseSize: Double?

    var body: some View {
        Group {
            if library.folderURL == nil {
                welcome
            } else {
                browser
            }
        }
        .frame(minWidth: 720, minHeight: 480)
        .toolbar { toolbarContent }
        .navigationTitle(library.folderURL?.lastPathComponent ?? "Hues")
    }

    // MARK: - Welcome

    private var welcome: some View {
        VStack(spacing: 16) {
            Image(systemName: "paintpalette")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            Text("Choose your inspiration folder")
                .font(.title2)
            Text("Hues only reads the folder — nothing is moved, renamed or changed.")
                .foregroundStyle(.secondary)
            Button("Choose Folder…") { library.chooseFolder() }
                .keyboardShortcut(.defaultAction)
            if !library.recentFolders.isEmpty {
                VStack(spacing: 6) {
                    Text("Recent")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 12)
                    ForEach(library.recentFolders, id: \.self) { path in
                        Button {
                            library.load(folderPath: path)
                        } label: {
                            Label((path as NSString).lastPathComponent, systemImage: "clock")
                        }
                        .buttonStyle(.link)
                        .help(path)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Browser

    @ViewBuilder
    private var browser: some View {
        let core = VStack(spacing: 0) {
            filterBar
            Divider()
            grid
        }
        #if LITE
        core
        #else
        core.searchable(
            text: $library.searchText,
            placement: .toolbar,
            prompt: "Search filenames and text in images"
        )
        #endif
    }

    private var filterBar: some View {
        HStack(spacing: 10) {
            allButton
            ForEach(ColorBin.allCases) { bin in
                colorDot(bin)
            }
            Divider().frame(height: 18)
            customColorControls
            #if !LITE
            Divider().frame(height: 18)
            typeFilterMenu
            #endif
            Spacer()
            Text(itemCountLabel(library.filteredRecords.count))
                .font(.callout)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var customColorControls: some View {
        HStack(spacing: 6) {
            ColorPicker("", selection: customColorBinding, supportsOpacity: false)
                .labelsHidden()
                .help("Filter by any color")
            TextField("#hex", text: $library.customHex)
                .textFieldStyle(.roundedBorder)
                .font(.callout.monospaced())
                .frame(width: 84)
                .onSubmit { library.applyCustomHex() }
            if library.customColor != nil {
                Button {
                    library.clearCustomColor()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Clear color filter")
            }
        }
    }

    private var typeFilterMenu: some View {
        Menu {
            Picker("Kind", selection: $library.kindFilter) {
                ForEach(KindFilter.allCases) { Text($0.label).tag($0) }
            }
            Picker("Orientation", selection: $library.orientationFilter) {
                ForEach(OrientationFilter.allCases) { Text($0.label).tag($0) }
            }
            Picker("Color", selection: $library.chromaFilter) {
                ForEach(ChromaFilter.allCases) { Text($0.label).tag($0) }
            }
            Picker("Text", selection: $library.textFilter) {
                ForEach(TextFilter.allCases) { Text($0.label).tag($0) }
            }
            Picker("People", selection: $library.peopleFilter) {
                ForEach(PeopleFilter.allCases) { Text($0.label).tag($0) }
            }
            if library.hasTypeFilters {
                Divider()
                Button("Reset Filters") { library.resetTypeFilters() }
            }
        } label: {
            Image(systemName: library.hasTypeFilters
                ? "line.3.horizontal.decrease.circle.fill"
                : "line.3.horizontal.decrease.circle")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Filter by kind, orientation, color, text and people")
    }

    private var customColorBinding: Binding<Color> {
        Binding(
            get: {
                if let c = library.customColor {
                    return Color(red: c.r, green: c.g, blue: c.b)
                }
                return Color.gray
            },
            set: { newValue in
                let ns = NSColor(newValue).usingColorSpace(.sRGB) ?? .gray
                library.setCustomColor(
                    r: Double(ns.redComponent),
                    g: Double(ns.greenComponent),
                    b: Double(ns.blueComponent)
                )
            }
        )
    }

    private var allButton: some View {
        Button {
            library.selectBin(nil)
        } label: {
            Text("All")
                .font(.callout.weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(
                    Capsule().fill(library.selectedBin == nil && library.customColor == nil
                        ? Color.accentColor.opacity(0.25) : Color.primary.opacity(0.06))
                )
        }
        .buttonStyle(.plain)
    }

    private func colorDot(_ bin: ColorBin) -> some View {
        let isSelected = library.selectedBin == bin
        return Button {
            library.selectBin(isSelected ? nil : bin)
        } label: {
            Circle()
                .fill(bin.displayColor)
                .frame(width: 22, height: 22)
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.15), lineWidth: 1))
                .overlay(
                    Circle()
                        .strokeBorder(Color.accentColor, lineWidth: isSelected ? 2.5 : 0)
                        .padding(-3)
                )
        }
        .buttonStyle(.plain)
        .help("\(bin.label) — \(library.count(for: bin).formatted())")
    }

    private var grid: some View {
        GeometryReader { geo in
            let spacing: CGFloat = 10
            let padding: CGFloat = 12
            let available = geo.size.width - padding * 2
            let columns = max(1, Int((available + spacing) / (library.thumbSize + spacing)))
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: columns),
                        spacing: spacing
                    ) {
                        ForEach(library.filteredRecords) { record in
                            ThumbCell(record: record, isSelected: library.selectedPath == record.path)
                                .id(record.path)
                                .onTapGesture(count: 2) {
                                    NSWorkspace.shared.open(record.url)
                                }
                                .onTapGesture {
                                    library.selectedPath = record.path
                                    gridFocused = true
                                }
                                .onDrag {
                                    NSItemProvider(contentsOf: record.url) ?? NSItemProvider()
                                }
                                .contextMenu {
                                    Button("Open") { NSWorkspace.shared.open(record.url) }
                                    Button("Quick Look") {
                                        claimQuickLookArrows()
                                        QuickLookController.shared.show(url: record.url)
                                    }
                                    Button("Reveal in Finder") {
                                        NSWorkspace.shared.activateFileViewerSelecting([record.url])
                                    }
                                    Divider()
                                    Button("Copy") {
                                        let pb = NSPasteboard.general
                                        pb.clearContents()
                                        pb.writeObjects([record.url as NSURL])
                                    }
                                    Button("Copy Path") {
                                        let pb = NSPasteboard.general
                                        pb.clearContents()
                                        pb.setString(record.path, forType: .string)
                                    }
                                    Divider()
                                    Button("Rename…") { renamePrompt(record) }
                                    Button("Move to Trash", role: .destructive) {
                                        library.moveToTrash(record)
                                    }
                                }
                        }
                    }
                    .padding(padding)
                }
                .onChange(of: library.selectedPath) { _, newValue in
                    if let newValue { proxy.scrollTo(newValue) }
                }
            }
            .onChange(of: columns, initial: true) { _, newValue in
                library.gridColumns = newValue
            }
        }
        .simultaneousGesture(
            MagnifyGesture()
                .onChanged { value in
                    if zoomBaseSize == nil { zoomBaseSize = library.thumbSize }
                    library.thumbSize = min(340, max(120, zoomBaseSize! * value.magnification))
                }
                .onEnded { _ in zoomBaseSize = nil }
        )
        .focusable()
        .focused($gridFocused)
        .focusEffectDisabled()
        .onKeyPress(.space) {
            if let path = library.selectedPath {
                claimQuickLookArrows()
                QuickLookController.shared.toggle(url: URL(fileURLWithPath: path))
                return .handled
            }
            return .ignored
        }
        .onKeyPress { press in
            guard press.key == .delete, press.modifiers.contains(.command) else { return .ignored }
            library.trashSelected()
            return .handled
        }
        .onKeyPress(.leftArrow) { library.moveSelection(dx: -1, dy: 0); return .handled }
        .onKeyPress(.rightArrow) { library.moveSelection(dx: 1, dy: 0); return .handled }
        .onKeyPress(.upArrow) { library.moveSelection(dx: 0, dy: -1); return .handled }
        .onKeyPress(.downArrow) { library.moveSelection(dx: 0, dy: 1); return .handled }
    }

    private func renamePrompt(_ record: ImageRecord) {
        let alert = NSAlert()
        alert.messageText = "Rename"
        alert.informativeText = record.fileName
        alert.addButton(withTitle: "Rename")
        alert.addButton(withTitle: "Cancel")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        field.stringValue = record.fileName
        alert.accessoryView = field
        alert.window.initialFirstResponder = field
        if alert.runModal() == .alertFirstButtonReturn {
            library.rename(record, to: field.stringValue)
        }
    }

    /// Route Quick Look arrow keys to this tab's library (the one that opened the panel).
    private func claimQuickLookArrows() {
        let lib = library
        QuickLookController.shared.onArrow = { [weak lib] dx, dy in
            lib?.moveSelection(dx: dx, dy: dy)
        }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup {
            if library.isIndexing {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    if library.progressTotal > 0 {
                        Text("\(library.progressDone.formatted())/\(library.progressTotal.formatted())")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                }
            }
            Menu {
                Picker("Sort By", selection: $library.sortKey) {
                    ForEach(SortKey.allCases) { key in
                        Text(key.label).tag(key)
                    }
                }
                .pickerStyle(.inline)
                Divider()
                Picker("Direction", selection: $library.sortAscending) {
                    Text("Ascending").tag(true)
                    Text("Descending").tag(false)
                }
                .pickerStyle(.inline)
            } label: {
                Image(systemName: "arrow.up.arrow.down")
            }
            .help("Sort: " + library.sortKey.label)
            Slider(value: $library.thumbSize, in: 120...340)
                .frame(width: 120)
            Button {
                Task {
                    await library.rescan()
                    #if !LITE
                    await library.visionPass()
                    #endif
                }
            } label: {
                Image(systemName: "arrow.clockwise")
            }
            .help("Rescan folder")
            .disabled(library.isIndexing)
            Button {
                library.chooseFolder()
            } label: {
                Image(systemName: "folder")
            }
            .help("Change folder")
        }
    }
}

// MARK: - Cell

struct ThumbCell: View {
    let record: ImageRecord
    let isSelected: Bool
    @EnvironmentObject var library: LibraryModel
    @State private var image: NSImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(Color(hex: record.dominantHex).opacity(0.15))
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .padding(4)
            }
            if record.isVideo {
                VStack {
                    Spacer()
                    HStack {
                        Image(systemName: "play.fill")
                            .font(.caption2)
                            .foregroundStyle(.white)
                            .padding(5)
                            .background(.black.opacity(0.55), in: Circle())
                        Spacer()
                    }
                }
                .padding(8)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 3)
        )
        .help(record.tooltip)
        .task(id: record.path) {
            image = await ThumbLoader.shared.load(url: library.thumbURL(for: record.path))
        }
    }
}

/// Small in-memory cache on top of the on-disk thumbnails.
final class ThumbLoader {
    static let shared = ThumbLoader()
    private let cache = NSCache<NSURL, NSImage>()

    init() { cache.countLimit = 800 }

    func load(url: URL) async -> NSImage? {
        if let cached = cache.object(forKey: url as NSURL) { return cached }
        let image = await Task.detached(priority: .userInitiated) {
            NSImage(contentsOf: url)
        }.value
        if let image { cache.setObject(image, forKey: url as NSURL) }
        return image
    }
}

extension Color {
    init(hex: String) {
        var value: UInt64 = 0
        let cleaned = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        Scanner(string: cleaned).scanHexInt64(&value)
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}
