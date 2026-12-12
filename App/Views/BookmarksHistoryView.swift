import SwiftUI

public struct BookmarksHistoryView: View {
    @ObservedObject public var store: BrowserStore
    @Environment(\.dismiss) private var dismiss
    @State private var selectedSection = 0

    public init(store: BrowserStore) {
        self.store = store
    }

    public var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Section", selection: $selectedSection) {
                    Text("Bookmarks").tag(0)
                    Text("History").tag(1)
                }
                .pickerStyle(.segmented)
                .padding()

                if selectedSection == 0 {
                    bookmarksList
                } else {
                    historyList
                }
            }
            .navigationTitle(selectedSection == 0 ? "Bookmarks" : "History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if selectedSection == 1 && !store.dataStore.history.isEmpty {
                        Button("Clear", role: .destructive) {
                            store.dataStore.clearHistory()
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var bookmarksList: some View {
        List {
            ForEach(store.dataStore.bookmarks) { bookmark in
                Button {
                    if let url = bookmark.url {
                        store.navigateActiveTab(to: url)
                        dismiss()
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(bookmark.title)
                            .font(.body)
                            .foregroundStyle(.primary)
                        Text(bookmark.urlString)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .onDelete { offsets in
                for index in offsets {
                    store.dataStore.removeBookmark(id: store.dataStore.bookmarks[index].id)
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private var historyList: some View {
        Group {
            if store.dataStore.history.isEmpty {
                ContentUnavailableView(
                    "No Browsing History",
                    systemImage: "clock",
                    description: Text("Visited pages in regular tabs appear here. Private tabs are never recorded.")
                )
            } else {
                List(store.dataStore.history) { entry in
                    Button {
                        if let url = entry.url {
                            store.navigateActiveTab(to: url)
                            dismiss()
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(entry.title)
                                .font(.body)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            HStack {
                                Text(entry.urlString)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                Spacer()
                                Text(entry.visitedAt, style: .time)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
    }
}
