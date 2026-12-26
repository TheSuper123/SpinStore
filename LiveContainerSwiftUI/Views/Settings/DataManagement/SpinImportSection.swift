//
//  SpinImportSection.swift
//  SpinStore
//
//  Copies apps, containers and tweaks from a LiveContainer folder picked in Files.
//  Never overwrites or deletes anything, in either folder.
//

import SwiftUI
import UniformTypeIdentifiers

enum SpinImporter {
    static let folders = ["Applications", "Data/Application", "Data/AppGroup", "Tweaks"]

    struct Result {
        var copied = 0
        var skipped = 0
        var failed: [String] = []
    }

    struct NotLiveContainerFolder: LocalizedError {
        var errorDescription: String? {
            SpinImporter.text(
                "W tym folderze nie ma podfolderu „Applications”. Wybierz folder LiveContainer z „Na moim iPhonie”.",
                "This folder has no “Applications” subfolder. Pick the LiveContainer folder under “On My iPhone”.")
        }
    }

    static func text(_ polish: String, _ english: String) -> String {
        Locale.preferredLanguages.first?.hasPrefix("pl") == true ? polish : english
    }

    static func run(from source: URL, to destination: URL) throws -> Result {
        let fm = FileManager.default
        var isDirectory: ObjCBool = false
        guard source.resolvingSymlinksInPath().path != destination.resolvingSymlinksInPath().path,
              fm.fileExists(atPath: source.appendingPathComponent("Applications").path, isDirectory: &isDirectory),
              isDirectory.boolValue
        else { throw NotLiveContainerFolder() }

        var result = Result()
        for folder in folders {
            let from = source.appendingPathComponent(folder)
            guard fm.fileExists(atPath: from.path) else { continue }
            let to = destination.appendingPathComponent(folder)
            try fm.createDirectory(at: to, withIntermediateDirectories: true)

            for name in try fm.contentsOfDirectory(atPath: from.path) where !name.hasPrefix(".") {
                let target = to.appendingPathComponent(name)
                if fm.fileExists(atPath: target.path) {
                    result.skipped += 1
                    continue
                }
                // Copy under a temporary name so an interrupted copy is never mistaken for a complete one.
                let partial = to.appendingPathComponent(".spinimport-" + name)
                do {
                    try? fm.removeItem(at: partial)
                    try fm.copyItem(at: from.appendingPathComponent(name), to: partial)
                    try fm.moveItem(at: partial, to: target)
                    result.copied += 1
                } catch {
                    try? fm.removeItem(at: partial)
                    result.failed.append("\(folder)/\(name): \(error.localizedDescription)")
                }
            }
        }
        return result
    }
}

struct SpinImportSection: View {
    @State private var picking = false
    @State private var working = false
    @State private var message: String?

    var body: some View {
        Section {
            Button {
                picking = true
            } label: {
                HStack {
                    Text(SpinImporter.text("Importuj z LiveContainera", "Import from LiveContainer"))
                    if working {
                        Spacer()
                        ProgressView()
                    }
                }
            }
            .disabled(working)
            .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { picked in
                switch picked {
                case .success(let url): importFolder(url)
                case .failure(let error): message = error.localizedDescription
                }
            }
            .alert("SpinStore", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(message ?? "")
            }
        } footer: {
            Text(SpinImporter.text(
                "Zamknij LiveContainera, a potem wskaż jego folder. Kopiuje aplikacje, ich dane i tweaki; niczego nie nadpisuje. Logowania zapisane w pęku kluczy nie są kopiowane.",
                "Close LiveContainer, then pick its folder. Copies apps, their data and tweaks; overwrites nothing. Keychain logins are not copied."))
        }
    }

    private func importFolder(_ url: URL) {
        working = true
        Task.detached(priority: .userInitiated) {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let summary: String
            do {
                let result = try SpinImporter.run(from: url, to: LCPath.docPath)
                var lines = [SpinImporter.text(
                    "Skopiowano: \(result.copied). Pominięto istniejące: \(result.skipped). Błędy: \(result.failed.count).",
                    "Copied: \(result.copied). Already present: \(result.skipped). Errors: \(result.failed.count).")]
                lines += result.failed.prefix(3)
                lines.append(SpinImporter.text("Zamknij i otwórz SpinStore ponownie.", "Close and reopen SpinStore."))
                summary = lines.joined(separator: "\n")
            } catch {
                summary = error.localizedDescription
            }
            await MainActor.run {
                working = false
                message = summary
            }
        }
    }
}
