import SwiftUI
import PhotosUI
import VisionKit
import ClearCartEngine

struct ContentView: View {
    @EnvironmentObject var analyzer: Analyzer
    @State private var photoItem: PhotosPickerItem?
    @State private var showLiveScanner = false
    @State private var isRecognizing = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    classifierBadge
                    inputCard
                    actionButtons
                    if let error = analyzer.initError {
                        Text(error).font(.footnote).foregroundStyle(.red)
                    }
                    if let analysis = analyzer.analysis {
                        AnalysisView(analysis: analysis)
                    }
                }
                .padding()
            }
            .navigationTitle("ClearCart")
            .background(Color(.systemBackground))
        }
        .onChange(of: photoItem) { newItem in
            guard let newItem else { return }
            Task { await recognizeFromPhoto(newItem) }
        }
        .sheet(isPresented: $showLiveScanner) { liveScannerSheet }
    }

    // MARK: subviews

    private var classifierBadge: some View {
        HStack(spacing: 6) {
            Image(systemName: analyzer.usingCoreML ? "cpu.fill" : "textformat")
            Text(analyzer.usingCoreML ? "On-device Core ML model" : "Keyword matcher")
            Spacer()
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Ingredients").font(.subheadline.weight(.semibold))
            ZStack(alignment: .topLeading) {
                if analyzer.inputText.isEmpty {
                    Text("Scan or paste an ingredients list…")
                        .foregroundStyle(.tertiary).padding(8)
                }
                TextEditor(text: $analyzer.inputText)
                    .frame(minHeight: 120)
                    .scrollContentBackground(.hidden)
            }
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private var actionButtons: some View {
        VStack(spacing: 10) {
            Button {
                analyzer.analyzeCurrent()
            } label: {
                Label("Analyze", systemImage: "checklist")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(analyzer.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            HStack(spacing: 10) {
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label(isRecognizing ? "Reading…" : "Photo", systemImage: "photo")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(isRecognizing)

                if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                    Button {
                        showLiveScanner = true
                    } label: {
                        Label("Live scan", systemImage: "camera.viewfinder")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }

                Button {
                    analyzer.loadSample()
                } label: {
                    Label("Sample", systemImage: "doc.text")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    @ViewBuilder private var liveScannerSheet: some View {
        if #available(iOS 16.0, *) {
            NavigationStack {
                LiveTextScanner { captured in
                    if !analyzer.inputText.isEmpty { analyzer.inputText += "\n" }
                    analyzer.inputText += captured
                }
                .ignoresSafeArea()
                .navigationTitle("Tap text to add")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") {
                            showLiveScanner = false
                            analyzer.analyzeCurrent()
                        }
                    }
                }
            }
        }
    }

    // MARK: photo OCR

    private func recognizeFromPhoto(_ item: PhotosPickerItem) async {
        isRecognizing = true
        defer { isRecognizing = false }
        guard let data = try? await item.loadTransferable(type: Data.self),
              let image = UIImage(data: data) else { return }
        let text = await TextRecognizer.recognize(image)
        await MainActor.run {
            analyzer.inputText = text
            analyzer.analyzeCurrent()
        }
    }
}
