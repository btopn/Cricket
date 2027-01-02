import SwiftUI
import UniformTypeIdentifiers

struct ModelLibrary: View {
  @ObservedObject var app: DictationSession
  @State private var query = ""
  @State private var error = ""
  @State private var importing = false
  @State private var revision = 0
  @State private var pending: String?
  @State private var codes: [String] = []

  private func key(_ pack: SpeechPack) -> String { pack.id == SpeechPack.bundled ? "" : pack.id }

  private var packs: [SpeechPack] {
    let search = query.trimmingCharacters(in: .whitespacesAndNewlines)
    let local = Set(
      SpeechPack.all.filter { $0.id != app.installing && SpeechPack.size($0.file) != nil }.map(\.id)
    )
    let current = app.pack.isEmpty ? SpeechPack.bundled : app.pack
    return SpeechPack.all.filter { pack in
      search.isEmpty || pack.id.localizedCaseInsensitiveContains(search)
        || pack.title.localizedCaseInsensitiveContains(search)
        || pack.languages.contains { SpeechPack.name($0).localizedCaseInsensitiveContains(search) }
    }.sorted { a, b in
      func rank(_ p: SpeechPack) -> Int { p.id == current ? 0 : local.contains(p.id) ? 1 : 2 }
      if rank(a) != rank(b) { return rank(a) < rank(b) }
      return SpeechPack.name(a.languages[0]) < SpeechPack.name(b.languages[0])
    }
  }

  private var imported: [String] {
    let files = (try? FileManager.default.contentsOfDirectory(atPath: SpeechPack.folder.path)) ?? []
    let known = Set(SpeechPack.all.map(\.id))
    return files.filter { $0.hasSuffix(".tzf") && !known.contains($0) }.sorted()
  }

  var body: some View {
    VStack(spacing: 12) {
      HStack(spacing: 10) {
        HStack(spacing: 8) {
          Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
          TextField("Search languages", text: $query).autocorrectionDisabled()
            .textInputAutocapitalization(.never).submitLabel(.search)
          if !query.isEmpty {
            Button {
              query = ""
            } label: {
              Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
            }.buttonStyle(.plain).accessibilityLabel("Clear search")
          }
        }.font(.system(size: 15)).padding(.horizontal, 13).frame(height: 40)
          .background(.primary.opacity(0.05), in: Capsule())
          .overlay(Capsule().strokeBorder(.primary.opacity(0.10)).allowsHitTesting(false))
        Button {
          importing = true
        } label: {
          Label("Import", systemImage: "plus")
        }.buttonStyle(SilverButton(height: 40))
          .disabled(app.installing != nil || app.recording || app.busy)
      }.padding(.horizontal, 16)
      ScrollView {
        LazyVStack(spacing: 9) {
          ForEach([app.downloadError, error].filter { !$0.isEmpty }, id: \.self) {
            Text($0).font(.system(size: 14)).foregroundStyle(.orange)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
          let results = packs
          if query.isEmpty { ForEach(imported, id: \.self) { importedRow($0).surface(14) } }
          ForEach(results) { row($0).surface(14) }
          if results.isEmpty { ContentUnavailableView.search(text: query) }
        }.id(revision).disabled(app.recording || app.busy)
          .padding(.horizontal, 16).padding(.bottom, 24)
      }.scrollIndicators(.hidden).scrollDismissesKeyboard(.immediately)
    }
    .fileImporter(
      isPresented: $importing, allowedContentTypes: [UTType(filenameExtension: "tzf") ?? .data]
    ) { result in
      Task {
        do {
          error = ""
          try await app.importModel(at: result.get())
          revision += 1
        } catch { self.error = error.localizedDescription }
      }
    }
    .alert(
      "Remove this model?",
      isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
      presenting: pending
    ) { name in
      Button("Remove", role: .destructive) {
        do {
          try FileManager.default.removeItem(at: SpeechPack.folder.appendingPathComponent(name))
          revision += 1
        } catch { self.error = error.localizedDescription }
      }
      Button("Cancel", role: .cancel) {}
    } message: {
      Text($0)
    }
    .task(id: app.pack) {
      guard !app.pack.isEmpty, !SpeechPack.all.contains(where: { $0.id == app.pack }) else {
        return
      }
      codes =
        (try? await app.engine.languages(at: SpeechPack.folder.appendingPathComponent(app.pack)))
        ?? []
    }
  }

  private func face(_ title: String, _ size: Int?, symbol: String, active: Bool) -> some View {
    HStack(spacing: 12) {
      Image(systemName: symbol).font(.system(size: 19))
        .foregroundStyle(active ? Color.primary : Color.gray)
      VStack(alignment: .leading, spacing: 3) {
        Text(title).font(.system(size: 16, weight: .semibold)).fixedSize(
          horizontal: false, vertical: true)
        if let size {
          Text(SpeechPack.mb(size)).font(.footnote).foregroundStyle(.secondary)
        }
      }
    }.accessibilityElement(children: .combine)
  }

  private func language(_ options: [String]) -> some View {
    ChoiceMenu(
      title: "Language", options: options, selection: $app.language, name: SpeechPack.name
    ).frame(maxWidth: 170, alignment: .trailing)
  }

  private func row(_ pack: SpeechPack) -> some View {
    let installed = SpeechPack.size(pack.file)
    let active = app.pack == key(pack)
    return HStack(spacing: 10) {
      face(
        pack.title, installed ?? pack.bytes,
        symbol: active
          ? "checkmark.circle.fill" : installed == nil ? "arrow.down.circle" : "internaldrive",
        active: active)
      Spacer(minLength: 4)
      if active {
        if pack.languages.count > 1 { language(pack.languages) }
      } else if installed != nil && app.installing != pack.id {
        if pack.id != SpeechPack.bundled { trash(pack.id) }
        Button("Use") {
          if !pack.languages.contains(app.language) { app.language = pack.languages[0] }
          app.pack = key(pack)
        }.buttonStyle(SilverButton())
      } else {
        DownloadPill(transfer: app.installing == pack.id ? app.transfer : nil) {
          app.download(pack)
        } cancel: {
          app.downloadTask?.cancel()
        }.disabled(app.installing != nil && app.installing != pack.id)
      }
    }
  }

  private func importedRow(_ name: String) -> some View {
    let active = app.pack == name
    return HStack(spacing: 10) {
      face(
        name, SpeechPack.size(SpeechPack.folder.appendingPathComponent(name)),
        symbol: active ? "checkmark.circle.fill" : "internaldrive", active: active)
      Spacer(minLength: 4)
      if active {
        if codes.count > 1 { language(codes) }
      } else {
        trash(name)
        Button("Use") {
          Task {
            do {
              let codes = try await app.engine.languages(
                at: SpeechPack.folder.appendingPathComponent(name))
              if !codes.contains(app.language) { app.language = codes[0] }
              app.pack = name
            } catch { self.error = error.localizedDescription }
          }
        }.buttonStyle(SilverButton())
      }
    }
  }

  private func trash(_ name: String) -> some View {
    Button {
      pending = name
    } label: {
      Image(systemName: "trash").font(.system(size: 14))
        .frame(width: SilverButton.height, height: SilverButton.height).controlSurface()
    }.buttonStyle(.plain).accessibilityLabel("Remove model")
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
            .padding(.horizontal, 14).frame(height: SilverButton.height).contentShape(Capsule())
        }
      }
    }
    .font(.system(size: 14, weight: .semibold)).lineLimit(1).fixedSize()
    .buttonStyle(.plain)
    .controlSurface()
    .animation(reduced ? nil : .spring(duration: 0.32, bounce: 0.16), value: transfer != nil)
  }
}

private struct TransferFace: View {
  @ObservedObject var transfer: ModelTransfer
  let cancel: () -> Void
  @Environment(\.accessibilityReduceMotion) private var reduced

  var body: some View {
    let percent = transfer.percent
    let label = percent == 0 ? "Connecting" : percent == 100 ? "Verifying" : "\(percent)%"
    ZStack(alignment: .leading) {
      LinearGradient(
        colors: [Color(white: 0.69), Color(white: 0.83), Color(white: 0.66), .white],
        startPoint: .leading, endPoint: .trailing
      )
      .frame(width: 132 * CGFloat(percent) / 100)
      .animation(reduced ? nil : .easeOut(duration: 0.18), value: percent)
      .opacity(transfer.installed ? 0 : 1)
      if transfer.installed {
        HStack(spacing: 5) {
          Image(systemName: "checkmark.circle.fill")
            .foregroundStyle(Color(uiColor: .systemGreen)).font(.system(size: 16))
          Text("Installed")
        }.frame(width: 132)
          .transition(reduced ? .identity : .opacity.combined(with: .scale(scale: 0.8)))
      } else {
        HStack(spacing: 0) {
          Text(label).monospacedDigit().frame(width: 95)
            .accessibilityLabel(
              percent == 0
                ? "Connecting"
                : percent == 100 ? "Verifying model" : "Downloading model, \(percent) percent")
          Rectangle().fill(.black.opacity(0.18)).frame(width: 1, height: 16)
          Button(action: cancel) {
            Image(systemName: "xmark").font(.system(size: 11, weight: .bold))
              .frame(width: 36, height: SilverButton.height).contentShape(Rectangle())
          }.accessibilityLabel("Cancel download")
        }
      }
    }
    .frame(width: 132, height: SilverButton.height).clipShape(Capsule())
    .animation(reduced ? nil : .spring(duration: 0.32, bounce: 0.24), value: transfer.installed)
  }
}
