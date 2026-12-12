import SwiftUI

public struct EngineDiagnosticsView: View {
    @ObservedObject public var store: BrowserStore
    @Environment(\.dismiss) private var dismiss
    @State private var report: EngineDiagnosticsReport?
    @State private var isRunning = false
    @State private var exportedJSON: String?

    private let probe = WebPlatformProbe()

    public init(store: BrowserStore) {
        self.store = store
    }

    public var body: some View {
        NavigationStack {
            Group {
                if isRunning && report == nil {
                    ProgressView("Probing active browser engine...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let report {
                    List {
                        Section("Environment") {
                            LabeledContent("Engine", value: report.engineKind)
                            LabeledContent("OS", value: report.osVersion)
                            LabeledContent("App", value: "\(report.appVersion) (\(report.buildNumber))")
                            LabeledContent("Context", value: report.inspectedURL)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("User-Agent")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(report.userAgent)
                                    .font(.caption2.monospaced())
                                    .textSelection(.enabled)
                            }
                        }

                        ForEach(groupedCategories(report.capabilities), id: \.0) { category, items in
                            Section(category) {
                                ForEach(items) { item in
                                    HStack(alignment: .top, spacing: 10) {
                                        Image(systemName: item.available ? "checkmark.circle.fill" : "xmark.circle.fill")
                                            .foregroundStyle(item.available ? .green : .orange)
                                            .padding(.top, 2)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(item.name)
                                                .font(.subheadline.weight(.medium))
                                            Text(item.detail)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                            if let ref = item.specReference, let url = URL(string: ref) {
                                                Button("Documentation ↗") {
                                                    store.navigateActiveTab(to: url)
                                                    dismiss()
                                                }
                                                .font(.caption2)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                } else {
                    ContentUnavailableView("Diagnostics Ready", systemImage: "waveform.path.ecg")
                }
            }
            .navigationTitle("Engine Diagnostics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if let report {
                        Button {
                            exportedJSON = report.prettyJSON()
                        } label: {
                            Label("Export JSON", systemImage: "square.and.arrow.up")
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack {
                        Button {
                            Task { await executeProbe() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        Button("Done") { dismiss() }
                    }
                }
            }
            .task {
                await executeProbe()
            }
            .sheet(isPresented: Binding(
                get: { exportedJSON != nil },
                set: { if !$0 { exportedJSON = nil } }
            )) {
                if let json = exportedJSON {
                    ActivityShareSheet(items: [json])
                }
            }
        }
    }

    private func executeProbe() async {
        isRunning = true
        report = await probe.runProbe(
            using: store.engine,
            activeTabID: store.activeTabID,
            hasLoadedPage: store.activeTab.url != nil
        )
        isRunning = false
    }

    private func groupedCategories(_ items: [PlatformCapabilityResult]) -> [(String, [PlatformCapabilityResult])] {
        var order: [String] = []
        var dict: [String: [PlatformCapabilityResult]] = [:]
        for item in items {
            if dict[item.category] == nil {
                order.append(item.category)
                dict[item.category] = []
            }
            dict[item.category]?.append(item)
        }
        return order.map { ($0, dict[$0] ?? []) }
    }
}
