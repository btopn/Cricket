import CryptoKit
import SwiftUI
import UniformTypeIdentifiers

// Publish progress only to the active button, without re-sorting the catalog per packet.
@MainActor final class ModelTransfer: ObservableObject {
  let id: String
  @Published private(set) var percent = 0
  @Published var installed = false

  init(id: String) { self.id = id }

  func advance(to value: Int) {
    if value > percent { percent = min(value, 100) }
  }
}

struct SpeechPack: Codable, Identifiable {
  let id: String
  let bytes: Int
  let digest: String
  let languages: [String]
  static let bundled = "en-ru-uk.tzf"
  static let revision = "0b8ad96c026b90e3d47e20fa2b3d7b0c87a68239"
  static let all: [SpeechPack] = {
    guard let file = Bundle.main.url(forResource: "Catalog", withExtension: "json"),
      let data = try? Data(contentsOf: file),
      let models = try? JSONDecoder().decode([SpeechPack].self, from: data)
    else { return [] }
    return models
  }()
  var remote: URL {
    URL(
      string:
        "https://huggingface.co/TelegramMessenger/TinyASR/resolve/\(Self.revision)/models/\(id).gz")!
  }
  static let folder = URL.applicationSupportDirectory.appendingPathComponent(
    "Cricket/Models", isDirectory: true)
  var file: URL {
    id == Self.bundled
      ? Bundle.main.resourceURL!.appendingPathComponent(id) : Self.folder.appendingPathComponent(id)
  }
  var path: String { id == Self.bundled ? "" : file.path }
  static func size(_ url: URL) -> Int? { try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize }
  static func mb(_ n: Int) -> String { String(format: "%.1f MB", Double(n) / 1_000_000) }
  var title: String {
    var names = [String]()
    for language in languages {
      let base = String(language.prefix { $0 != "-" && $0 != "_" })
      let name = Self.name(base)
      if !names.contains(name) { names.append(name) }
    }
    if names.count == 1 && languages.count > 1 {
      return names[0] + " (\(languages.count) variants)"
    }
    return names.joined(separator: ", ")
  }
  static func name(_ code: String) -> String {
    let parts = code.split(maxSplits: 1, whereSeparator: { $0 == "-" || $0 == "_" })
    guard let base = parts.first else { return code }
    let language = Locale.current.localizedString(forLanguageCode: String(base)) ?? String(base)
    guard parts.count > 1 else { return language }
    let suffix = String(parts[1])
    let description =
      suffix.count == 2
      ? Locale.current.localizedString(forRegionCode: suffix)
      : suffix.count == 4 ? Locale.current.localizedString(forScriptCode: suffix.capitalized) : nil
    return language + " · " + (description ?? suffix)
  }

  func install(
    in directory: URL = Self.folder, engine: Engine,
    progress: @escaping @MainActor @Sendable (Int) -> Void = { _ in }
  ) async throws -> URL {
    let session = URLSession(configuration: .ephemeral)
    // This ephemeral session only owns this archive. Sample the task at a bounded
    // rate, since async download(from:) can skip delegate byte callbacks.
    let meter = Task {
      var last = 0
      while !Task.isCancelled {
        try await Task.sleep(for: .milliseconds(80))
        guard let task = await session.allTasks.first else { continue }
        let percent = min(99, Int(task.countOfBytesReceived * 100 / Int64(bytes)))
        if percent > last {
          last = percent
          await progress(percent)
        }
      }
    }
    defer {
      meter.cancel()
      session.finishTasksAndInvalidate()
    }
    let (archive, response) = try await session.download(from: remote)
    meter.cancel()
    let fm = FileManager.default
    defer { try? fm.removeItem(at: archive) }
    guard (response as? HTTPURLResponse)?.statusCode == 200, Self.size(archive) == bytes else {
      throw Failure("Incomplete download. Try again.")
    }
    await progress(100)
    try Task.checkCancellation()
    let data = try Data(contentsOf: archive, options: .mappedIfSafe)
    guard SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == digest else {
      throw Failure("Model verification failed. Download discarded.")
    }
    try Task.checkCancellation()
    try fm.createDirectory(at: directory, withIntermediateDirectories: true)
    let staging = directory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: staging) }
    try Data().write(to: staging)
    let output = try FileHandle(forWritingTo: staging)
    #if os(macOS)
      let unzip = Process()
      unzip.executableURL = URL(fileURLWithPath: "/usr/bin/gzip")
      unzip.arguments = ["-dc", archive.path]
      unzip.standardOutput = output
      try unzip.run()
      unzip.waitUntilExit()
      try output.close()
      guard unzip.terminationStatus == 0 else { throw Failure("Could not unpack model.") }
    #else
      try Gunzip.expand(data, to: output)
      try output.close()
    #endif
    let codes = try await engine.languages(at: staging)
    guard languages.allSatisfy(codes.contains) else { throw Failure("Language mismatch.") }
    try Task.checkCancellation()
    let result = directory.appendingPathComponent(id)
    try fm.moveItem(at: staging, to: result)
    return result
  }
}

#if os(macOS)
extension App {
  func importModel(at url: URL) async throws -> [String] {
    guard url.isFileURL, url.pathExtension.lowercased() == "tzf",
      (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true
    else { throw Failure("Choose a local .tzf model file.") }
    guard !recording, !busy, installing == nil else { throw Failure("Cricket is busy. Try again.") }
    let codes = try await engine.languages(at: url)
    try Task.checkCancellation()
    guard !recording, !busy, installing == nil else { throw Failure("Cricket is busy. Try again.") }
    if !codes.contains(language) { language = codes[0] }
    pack = url.path
    return codes
  }
}

private struct ModelSearch: NSViewRepresentable {
  @Binding var query: String

  final class Coordinator: NSObject, NSSearchFieldDelegate {
    @Binding var query: String
    init(query: Binding<String>) { _query = query }

    func controlTextDidChange(_ notification: Notification) {
      guard let field = notification.object as? NSSearchField else { return }
      query = field.stringValue
    }
  }

  func makeCoordinator() -> Coordinator { Coordinator(query: $query) }

  func makeNSView(context: Context) -> NSSearchField {
    let field = NSSearchField()
    field.controlSize = .large
    field.focusRingType = .none
    field.placeholderString = "Search languages or packs"
    field.setAccessibilityLabel("Search languages or packs")
    field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    field.delegate = context.coordinator
    return field
  }

  func updateNSView(_ field: NSSearchField, context: Context) {
    if field.stringValue != query { field.stringValue = query }
  }
}

struct ModelLibrary: View {
  @ObservedObject var app: App
  @State private var query = ""
  @State private var error = ""
  @State private var imported: [String] = []
  @State private var revision = 0
  @State private var pending: SpeechPack?
  private var term: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
  private var packs: [SpeechPack] {
    let active = app.pack
    let search = term
    let local = Set(
      SpeechPack.all.filter { $0.id != app.installing && SpeechPack.size($0.file) != nil }.map(\.id)
    )
    return SpeechPack.all.filter { pack in
      search.isEmpty || pack.id.localizedCaseInsensitiveContains(search)
        || pack.title.localizedCaseInsensitiveContains(search)
        || pack.languages.contains { SpeechPack.name($0).localizedCaseInsensitiveContains(search) }
    }.sorted { a, b in
      func rank(_ p: SpeechPack) -> Int { p.path == active ? 0 : local.contains(p.id) ? 1 : 2 }
      if rank(a) != rank(b) { return rank(a) < rank(b) }
      return SpeechPack.name(a.languages[0]) < SpeechPack.name(b.languages[0])
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        ModelSearch(query: $query)
          .frame(maxWidth: .infinity).frame(height: SilverButton.height)
          .background(.primary.opacity(0.035), in: Capsule())
          .overlay(Capsule().strokeBorder(.primary.opacity(0.10)).allowsHitTesting(false))
        Button {
          chooseFile()
        } label: {
          Label("Import .tzf", systemImage: "plus")
        }.buttonStyle(SilverButton()).disabled(app.installing != nil || app.recording || app.busy)
      }
      if !app.downloadError.isEmpty {
        Text(app.downloadError).foregroundStyle(.orange).fixedSize(
          horizontal: false, vertical: true)
      }
      if !error.isEmpty {
        Text(error).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
      }
      if !app.pack.isEmpty && !SpeechPack.all.contains(where: { $0.path == app.pack }) {
        HStack {
          Text(URL(fileURLWithPath: app.pack).lastPathComponent).lineLimit(1)
          if let n = SpeechPack.size(URL(fileURLWithPath: app.pack)) {
            Text(SpeechPack.mb(n)).foregroundStyle(.secondary)
          }
          if imported.isEmpty {
            TextField("Language code", text: $app.language).frame(width: 90)
          } else {
            languageMenu(imported)
          }
        }.disabled(app.recording || app.busy)
      }
      ScrollView {
        LazyVStack(spacing: 7) {
          let results = packs
          ForEach(results) { pack in
            row(pack).surface(12).disabled(app.recording || app.busy)
          }
          if results.isEmpty { ContentUnavailableView.search(text: query) }
        }.id(revision)
      }
    }.buttonStyle(SilverButton())

      .alert(
        "Remove downloaded model?",
        isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
        presenting: pending
      ) { pack in
        Button("Remove", role: .destructive) {
          do {
            try FileManager.default.removeItem(at: pack.file)
            revision += 1
          } catch { self.error = error.localizedDescription }
        }
        Button("Cancel", role: .cancel) {}
      } message: { pack in
        Text(pack.id)
      }
      .task(id: app.pack) {
        guard !app.pack.isEmpty, !SpeechPack.all.contains(where: { $0.path == app.pack }) else {
          return
        }
        let file = URL(fileURLWithPath: app.pack)
        let codes = try? await app.engine.languages(at: file)
        if !Task.isCancelled { imported = codes ?? [] }
      }
  }

  private func languageMenu(_ codes: [String]) -> some View {
    ChoiceMenu(
      title: "Language", options: codes, selection: $app.language,
      width: 218, name: SpeechPack.name
    )
    .frame(maxWidth: 160, alignment: .trailing)
  }

  private func row(_ pack: SpeechPack) -> some View {
    let installed = SpeechPack.size(pack.file)
    let active = app.pack == pack.path
    return HStack(spacing: 10) {
      Image(
        systemName: active
          ? "checkmark.circle.fill" : installed == nil ? "arrow.down.circle" : "internaldrive"
      )
      .font(.system(size: 16)).foregroundStyle(active ? Color.primary : Color.gray)
      VStack(alignment: .leading, spacing: 5) {
        Text(pack.title).font(.headline).lineLimit(
          2)
        Text(SpeechPack.mb(installed ?? pack.bytes))
          .font(.caption).foregroundStyle(.secondary)
      }
      Spacer()
      if active {
        if pack.languages.count > 1 { languageMenu(pack.languages) }
      } else if installed != nil && app.installing != pack.id {
        Button("Use") {
          let match = pack.languages.first {
            !term.isEmpty
              && (SpeechPack.name($0).localizedCaseInsensitiveContains(term)
                || $0 == term.lowercased())
          }
          app.language =
            match ?? (pack.languages.contains(app.language) ? app.language : pack.languages[0])
          app.pack = pack.path
        }
        if pack.id != SpeechPack.bundled {
          Button {
            pending = pack
          } label: {
            Image(systemName: "trash").frame(width: 28, height: 28).controlSurface()
          }.buttonStyle(.plain).help("Remove model")
        }
      } else {
        DownloadPill(transfer: app.transfer?.id == pack.id ? app.transfer : nil) {
          error = ""
          app.download(pack)
        } cancel: {
          app.downloadTask?.cancel()
        }
        .disabled(app.installing != nil && app.installing != pack.id)
        .opacity(app.installing != nil && app.installing != pack.id ? 0.5 : 1)
      }
    }
  }

  private func chooseFile() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [UTType(filenameExtension: "tzf") ?? .data]
    guard panel.runModal() == .OK, let url = panel.url else { return }
    Task {
      do {
        imported = try await app.importModel(at: url)
        error = ""
      } catch { self.error = error.localizedDescription }
    }
  }
}

private struct DownloadPress: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduced
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .scaleEffect(configuration.isPressed && !reduced ? 0.92 : 1)
      .opacity(configuration.isPressed ? 0.82 : 1)
      .animation(
        reduced ? nil : .spring(duration: 0.23, bounce: 0.28), value: configuration.isPressed)
  }
}

private struct DownloadPill: View {
  let transfer: ModelTransfer?
  let start: () -> Void
  let cancel: () -> Void
  @Environment(\.accessibilityReduceMotion) private var reduced

  var body: some View {
    ZStack {
      if let transfer {
        TransferFace(transfer: transfer, cancel: cancel)
      } else {
        Button(action: start) {
          Label("Download", systemImage: "arrow.down")
            .frame(width: 108, height: 30).contentShape(Capsule())
        }.help("Download from Hugging Face")
      }
    }
    .font(.system(size: 12, weight: .semibold))
    .buttonStyle(DownloadPress())
    .controlSurface()
    .animation(reduced ? nil : .spring(duration: 0.32, bounce: 0.16), value: transfer != nil)
  }
}

private struct TransferFace: View {
  @ObservedObject var transfer: ModelTransfer
  let cancel: () -> Void
  @Environment(\.accessibilityReduceMotion) private var reduced

  var body: some View {
    let complete = transfer.installed
    let percent = transfer.percent
    let label = percent == 0 ? "Connecting" : percent == 100 ? "Verifying" : "\(percent)%"
    ZStack(alignment: .leading) {
      LinearGradient(
        colors: [Color(white: 0.69), Color(white: 0.83), Color(white: 0.66), .white],
        startPoint: .leading, endPoint: .trailing
      )
      .frame(width: 120 * CGFloat(percent) / 100)
      .animation(reduced ? nil : .easeOut(duration: 0.18), value: percent)
      .opacity(complete ? 0 : 1)
      if percent == 0 && !reduced {
        ConnectionGlint()
      }
      if complete {
        HStack(spacing: 5) {
          Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(nsColor: .systemGreen))
            .font(.system(size: 16))
          Text("Installed")
        }.frame(width: 120).transition(
          reduced ? .identity : .opacity.combined(with: .scale(scale: 0.8)))
      } else {
        HStack(spacing: 0) {
          Text(label).monospacedDigit().frame(width: 86)
            .accessibilityLabel(
              percent == 0
                ? "Connecting"
                : percent == 100 ? "Verifying model" : "Downloading model, \(percent) percent")
          Rectangle().fill(.black.opacity(0.18)).frame(width: 1, height: 14)
          Button(action: cancel) {
            Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
              .frame(width: 33, height: 30).contentShape(Rectangle())
          }.accessibilityLabel("Cancel download").help("Cancel download")
        }
      }
    }
    .frame(width: 120, height: 30).clipShape(Capsule())
    .animation(reduced ? nil : .spring(duration: 0.32, bounce: 0.24), value: complete)
  }
}

private struct ConnectionGlint: View {
  @State private var sweeping = false
  var body: some View {
    LinearGradient(
      colors: [.clear, .black.opacity(0.18), .clear],
      startPoint: .leading, endPoint: .trailing
    )
    .frame(width: 60, height: 30)
    .offset(x: sweeping ? 120 : -60)
    .allowsHitTesting(false)
    .onAppear {
      withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: false)) {
        sweeping = true
      }
    }
  }
}
#endif
