import SwiftUI

public struct TabSwitcherView: View {
    @ObservedObject public var store: BrowserStore
    @Environment(\.dismiss) private var dismiss
    @State private var showPrivateSection: Bool = false

    public init(store: BrowserStore) {
        self.store = store
        _showPrivateSection = State(initialValue: store.activeTab.isPrivate)
    }

    private var displayedTabs: [BrowserTab] {
        showPrivateSection ? store.privateTabs : store.normalTabs
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Mode", selection: $showPrivateSection) {
                    Text("Tabs (\(store.normalTabs.count))").tag(false)
                    Text("Private (\(store.privateTabs.count))").tag(true)
                }
                .pickerStyle(.segmented)
                .padding()

                if displayedTabs.isEmpty {
                    ContentUnavailableView(
                        showPrivateSection ? "No Private Tabs" : "No Open Tabs",
                        systemImage: showPrivateSection ? "eye.slash" : "square.on.square",
                        description: Text(
                            showPrivateSection
                                ? "Private tabs use an isolated, non-persistent data store."
                                : "Tap + to open a new browser tab."
                        )
                    )
                } else {
                    List {
                        ForEach(displayedTabs) { tab in
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        if tab.id == store.activeTabID {
                                            Circle()
                                                .fill(tab.isPrivate ? Color.purple : Color.accentColor)
                                                .frame(width: 8, height: 8)
                                        }
                                        Text(tab.title)
                                            .font(.headline)
                                            .lineLimit(1)
                                    }
                                    Text(tab.url?.absoluteString ?? "Start Page")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                                Button {
                                    store.closeTab(tab.id)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture {
                                store.selectTab(tab.id)
                                dismiss()
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle(showPrivateSection ? "Private Tabs" : "Tabs")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if showPrivateSection && !store.privateTabs.isEmpty {
                        Button("Close All", role: .destructive) {
                            store.closeAllPrivateTabs()
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack {
                        Button {
                            store.openNewTab(isPrivate: showPrivateSection)
                            dismiss()
                        } label: {
                            Image(systemName: "plus")
                        }
                        Button("Done") { dismiss() }
                    }
                }
            }
        }
    }
}
