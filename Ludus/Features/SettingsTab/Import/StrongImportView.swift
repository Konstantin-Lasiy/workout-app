import LudusCore
import LudusUI
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Imports a Strong CSV export into Ludus.
///
/// Four screens in one `NavigationStack`, switched on `StrongImportModel.Phase`:
/// pick a file, review the dry run, watch the progress, read the result. The
/// import never writes anything until the user has seen the preview and dealt
/// with every exercise name Ludus could not match on its own.
///
/// INTEGRATION: the Settings tab links here with
/// `NavigationLink("Import from Strong") { StrongImportView() }`.
struct StrongImportView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var model = StrongImportModel()
    @State private var isPickingFile = false

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Import from Strong")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar }
        }
        .fileImporter(
            isPresented: $isPickingFile,
            allowedContentTypes: [.commaSeparatedText, .text, .data],
            allowsMultipleSelection: false
        ) { outcome in
            switch outcome {
            case .success(let urls):
                guard let url = urls.first else { return }
                Task {
                    await model.load(
                        url: url,
                        container: modelContext.container,
                        unit: settings.displayUnit
                    )
                }
            case .failure(let error):
                model.errorMessage = error.localizedDescription
            }
        }
        .alert(
            "Import failed",
            isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } }
            ),
            actions: { Button("OK", role: .cancel) { model.errorMessage = nil } },
            message: { Text(model.errorMessage ?? "") }
        )
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .idle:
            filePickerScreen
        case .reading:
            ProgressView("Reading the export…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .reviewing:
            if let preview = model.preview {
                StrongImportPreviewScreen(
                    preview: preview,
                    fileName: model.fileName,
                    resolve: { model.resolve($0, as: $1) },
                    startImport: {
                        Task { await model.runImport(container: modelContext.container) }
                    }
                )
            }
        case .importing(let fraction):
            importingScreen(fraction: fraction)
        case .finished:
            if let result = model.result {
                StrongImportResultScreen(result: result, done: { dismiss() })
            }
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            if model.phase == .reviewing {
                Button("Cancel") { model.reset() }
            } else if model.phase == .idle || model.phase == .finished {
                Button("Close") { dismiss() }
            }
        }
    }

    // MARK: - Screens

    private var filePickerScreen: some View {
        VStack(spacing: Tokens.Spacing.xl) {
            Spacer()

            Image(systemName: "square.and.arrow.down.on.square")
                .font(.system(size: 56))
                .foregroundStyle(.tint)

            VStack(spacing: Tokens.Spacing.sm) {
                Text("Bring your history across")
                    .font(.title2.weight(.semibold))
                Text(
                    """
                    In Strong, open Settings and choose Export Data. \
                    Save the CSV somewhere Files can see it, then pick it here.
                    """
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            }
            .padding(.horizontal, Tokens.Spacing.xl)

            VStack(spacing: Tokens.Spacing.md) {
                Button {
                    isPickingFile = true
                } label: {
                    Label("Choose CSV File", systemImage: "doc.text")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)

                Text("Nothing is written until you have seen a preview.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, Tokens.Spacing.xl)

            #if DEBUG
            debugLoadButton
            #endif

            Spacer()
        }
    }

    private func importingScreen(fraction: Double) -> some View {
        VStack(spacing: Tokens.Spacing.lg) {
            ProgressView(value: fraction) {
                Text("Importing your history")
                    .font(.headline)
            } currentValueLabel: {
                Text("\(Int(fraction * 100))%")
                    .font(Tokens.TypeStyle.numeric)
                    .foregroundStyle(.secondary)
            }
            .progressViewStyle(.linear)
            .padding(.horizontal, Tokens.Spacing.xl)

            Text("Keep the app open until this finishes.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    #if DEBUG
    /// Development harness. `fileImporter` needs a document provider, which a
    /// freshly booted simulator has nothing in, so this reads any CSV dropped
    /// into the app's own Documents directory:
    ///
    /// ```sh
    /// cp export.csv "$(xcrun simctl get_app_container <device> com.lasiy.ludus data)/Documents/"
    /// ```
    ///
    /// Debug builds only; it never ships.
    private var debugLoadButton: some View {
        Button("Load from Documents (debug)") {
            let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            let candidates = (try? FileManager.default.contentsOfDirectory(
                at: documents, includingPropertiesForKeys: nil
            )) ?? []
            guard let url = candidates.first(where: { $0.pathExtension.lowercased() == "csv" }) else {
                model.errorMessage = "No CSV in \(documents.path)"
                return
            }
            Task {
                await model.load(
                    url: url,
                    container: modelContext.container,
                    unit: settings.displayUnit
                )
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }
    #endif
}

#Preview("Import from Strong") {
    StrongImportView()
        .environment(AppSettings())
        .modelContainer(for: LudusSchema.models, inMemory: true)
}
