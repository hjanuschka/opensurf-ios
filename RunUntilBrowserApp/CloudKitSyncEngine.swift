import CloudKit
import Foundation
import UIKit

// MARK: - CloudKit Private DB Sync (App-Layer Only — Zero CloudKit in ChromiumWebKit.xcframework)

public struct SyncedTabSnapshot: Identifiable, Codable, Hashable {
    public let id: String
    public var title: String
    public var urlString: String
    public var deviceName: String
    public var updatedAt: Date

    public init(id: String, title: String, urlString: String, deviceName: String, updatedAt: Date = Date()) {
        self.id = id
        self.title = title
        self.urlString = urlString
        self.deviceName = deviceName
        self.updatedAt = updatedAt
    }
}

public enum CloudKitSyncState: Equatable {
    case disabled
    case awaitingEntitlement
    case noICloudAccount
    case syncing
    case synced(Date)
    case error(String)

    public var label: String {
        switch self {
        case .disabled:
            return "Off (Local Only)"
        case .awaitingEntitlement:
            return "Ready — Enable iCloud CloudKit container in Portal"
        case .noICloudAccount:
            return "Sign in to iCloud in iOS Settings"
        case .syncing:
            return "Syncing via Private iCloud DB..."
        case .synced(let date):
            let fmt = RelativeDateTimeFormatter()
            fmt.unitsStyle = .abbreviated
            return "Synced \(fmt.localizedString(for: date, relativeTo: Date()))"
        case .error(let msg):
            return "Sync error: \(msg)"
        }
    }
}

public struct CloudKitSyncPayload: Equatable {
    public var bookmarks: [BrowserBookmark]
    public var deletedBookmarkIDs: Set<UUID>
    public var history: [HistoryEntry]
    public var openTabs: [SyncedTabSnapshot]
    public var searchEngine: EUSearchEngine
    public var blockThirdPartyCookies: Bool
    public var httpsFirst: Bool
    public var updatedAt: Date

    public init(
        bookmarks: [BrowserBookmark],
        deletedBookmarkIDs: Set<UUID> = [],
        history: [HistoryEntry],
        openTabs: [SyncedTabSnapshot],
        searchEngine: EUSearchEngine,
        blockThirdPartyCookies: Bool,
        httpsFirst: Bool,
        updatedAt: Date = Date()
    ) {
        self.bookmarks = bookmarks
        self.deletedBookmarkIDs = deletedBookmarkIDs
        self.history = history
        self.openTabs = openTabs
        self.searchEngine = searchEngine
        self.blockThirdPartyCookies = blockThirdPartyCookies
        self.httpsFirst = httpsFirst
        self.updatedAt = updatedAt
    }
}

// MARK: - Deterministic Conflict Resolution & CKRecord Mapping
public enum CloudKitRecordSchema {
    public static let containerIdentifier = "iCloud.com.rununtil.browser"
    public static let zoneName = "RunUntilBrowserSyncZone"
    public static let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)

    public static let bookmarkType = "RUBookmark"
    public static let historyType = "RUHistoryEntry"
    public static let openTabType = "RUOpenTab"
    public static let prefsType = "RUBrowserPrefs"
    public static let prefsRecordName = "prefs-v1"

    public static func record(from bookmark: BrowserBookmark) -> CKRecord {
        let rid = CKRecord.ID(recordName: "bm-\(bookmark.id.uuidString)", zoneID: zoneID)
        let rec = CKRecord(recordType: bookmarkType, recordID: rid)
        rec["uuid"] = bookmark.id.uuidString as CKRecordValue
        rec["title"] = bookmark.title as CKRecordValue
        rec["urlString"] = bookmark.urlString as CKRecordValue
        rec["tag"] = bookmark.tag as CKRecordValue
        rec["updatedAt"] = Date() as CKRecordValue
        return rec
    }

    public static func bookmark(from record: CKRecord) -> BrowserBookmark? {
        guard record.recordType == bookmarkType,
              let urlString = record["urlString"] as? String,
              let title = record["title"] as? String else { return nil }
        let uuid = (record["uuid"] as? String).flatMap(UUID.init(uuidString:)) ?? UUID()
        let tag = (record["tag"] as? String) ?? "ICLOUD"
        return BrowserBookmark(id: uuid, title: title, urlString: urlString, tag: tag)
    }

    public static func record(from entry: HistoryEntry) -> CKRecord {
        let rid = CKRecord.ID(recordName: "hist-\(entry.id.uuidString)", zoneID: zoneID)
        let rec = CKRecord(recordType: historyType, recordID: rid)
        rec["uuid"] = entry.id.uuidString as CKRecordValue
        rec["title"] = entry.title as CKRecordValue
        rec["urlString"] = entry.urlString as CKRecordValue
        rec["visitedAt"] = entry.visitedAt as CKRecordValue
        return rec
    }

    public static func historyEntry(from record: CKRecord) -> HistoryEntry? {
        guard record.recordType == historyType,
              let urlString = record["urlString"] as? String,
              let title = record["title"] as? String else { return nil }
        let uuid = (record["uuid"] as? String).flatMap(UUID.init(uuidString:)) ?? UUID()
        let visitedAt = (record["visitedAt"] as? Date) ?? Date()
        return HistoryEntry(id: uuid, title: title, urlString: urlString, visitedAt: visitedAt)
    }

    public static func record(from tab: SyncedTabSnapshot) -> CKRecord {
        let rid = CKRecord.ID(recordName: "tab-\(tab.id)", zoneID: zoneID)
        let rec = CKRecord(recordType: openTabType, recordID: rid)
        rec["tabID"] = tab.id as CKRecordValue
        rec["title"] = tab.title as CKRecordValue
        rec["urlString"] = tab.urlString as CKRecordValue
        rec["deviceName"] = tab.deviceName as CKRecordValue
        rec["updatedAt"] = tab.updatedAt as CKRecordValue
        return rec
    }

    public static func openTab(from record: CKRecord) -> SyncedTabSnapshot? {
        guard record.recordType == openTabType,
              let id = record["tabID"] as? String,
              let urlString = record["urlString"] as? String else { return nil }
        let title = (record["title"] as? String) ?? urlString
        let deviceName = (record["deviceName"] as? String) ?? "Other Device"
        let updatedAt = (record["updatedAt"] as? Date) ?? Date()
        return SyncedTabSnapshot(id: id, title: title, urlString: urlString, deviceName: deviceName, updatedAt: updatedAt)
    }

    public static func prefsRecord(searchEngine: EUSearchEngine, block3P: Bool, httpsFirst: Bool) -> CKRecord {
        let rid = CKRecord.ID(recordName: prefsRecordName, zoneID: zoneID)
        let rec = CKRecord(recordType: prefsType, recordID: rid)
        rec["searchEngine"] = searchEngine.rawValue as CKRecordValue
        rec["blockThirdPartyCookies"] = (block3P ? 1 : 0) as CKRecordValue
        rec["httpsFirst"] = (httpsFirst ? 1 : 0) as CKRecordValue
        rec["updatedAt"] = Date() as CKRecordValue
        return rec
    }
}

public enum CloudKitMergeEngine {
    /// Deterministic merge: preserves local bookmarks, applies remote additions, honours tombstones, deduplicates by URL.
    public static func mergeBookmarks(
        local: [BrowserBookmark],
        remote: [BrowserBookmark],
        deletedIDs: Set<UUID>
    ) -> [BrowserBookmark] {
        var byURL: [String: BrowserBookmark] = [:]
        var orderedURLs: [String] = []

        for bm in local where !deletedIDs.contains(bm.id) {
            if byURL[bm.urlString] == nil {
                orderedURLs.append(bm.urlString)
            }
            byURL[bm.urlString] = bm
        }
        for bm in remote where !deletedIDs.contains(bm.id) {
            if byURL[bm.urlString] == nil {
                orderedURLs.append(bm.urlString)
                byURL[bm.urlString] = bm
            }
        }
        return orderedURLs.compactMap { byURL[$0] }
    }

    /// Deterministic merge: deduplicates by URL keeping the most recent visit timestamp, capped at 200 items.
    public static func mergeHistory(local: [HistoryEntry], remote: [HistoryEntry], limit: Int = 200) -> [HistoryEntry] {
        var newestByURL: [String: HistoryEntry] = [:]
        for entry in local + remote {
            if let existing = newestByURL[entry.urlString] {
                if entry.visitedAt > existing.visitedAt {
                    newestByURL[entry.urlString] = entry
                }
            } else {
                newestByURL[entry.urlString] = entry
            }
        }
        return newestByURL.values
            .sorted(by: { $0.visitedAt > $1.visitedAt })
            .prefix(limit)
            .map { $0 }
    }
}

// MARK: - Chrome / Safari Netscape Bookmarks.html Codec (1-Tap Import & Export)
public enum ChromeBookmarkHTMLCodec {
    public static func parse(_ html: String) -> [BrowserBookmark] {
        let pattern = #"<A[^>]*HREF="([^"]+)"[^>]*>([^<]+)</A>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }
        let ns = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: ns.length))
        var seen = Set<String>()
        var out: [BrowserBookmark] = []
        for m in matches {
            guard m.numberOfRanges >= 3 else { continue }
            let url = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            let rawTitle = ns.substring(with: m.range(at: 2)).trimmingCharacters(in: .whitespacesAndNewlines)
            guard (url.hasPrefix("http://") || url.hasPrefix("https://")), !seen.contains(url) else { continue }
            seen.insert(url)
            let title = rawTitle
                .replacingOccurrences(of: "&amp;", with: "&")
                .replacingOccurrences(of: "&lt;", with: "<")
                .replacingOccurrences(of: "&gt;", with: ">")
                .replacingOccurrences(of: "&quot;", with: "\"")
            out.append(BrowserBookmark(title: title.isEmpty ? url : title, urlString: url, tag: "IMPORT"))
        }
        return out
    }

    public static func export(_ bookmarks: [BrowserBookmark]) -> String {
        var lines = [
            "<!DOCTYPE NETSCAPE-Bookmark-file-1>",
            "<META HTTP-EQUIV=\"Content-Type\" CONTENT=\"text/html; charset=UTF-8\">",
            "<TITLE>RunUntil Browser Bookmarks</TITLE>",
            "<H1>RunUntil Browser Bookmarks</H1>",
            "<DL><p>"
        ]
        for bm in bookmarks {
            let safeTitle = bm.title
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
            lines.append("    <DT><A HREF=\"\(bm.urlString)\">\(safeTitle)</A>")
        }
        lines.append("</DL><p>")
        return lines.joined(separator: "\n")
    }
}

// MARK: - Live Private iCloud CloudKit Sync Engine
@MainActor
public final class CloudKitSyncEngine: ObservableObject {
    private static let changeTokenKey = "com.rununtil.browser.cloudkit.zoneToken.v1"

    @Published public private(set) var state: CloudKitSyncState = .disabled
    @Published public private(set) var remoteDeviceTabs: [SyncedTabSnapshot] = []

    public let containerIdentifier: String
    public var currentDeviceName: String { UIDevice.current.name }

    public init(containerIdentifier: String = CloudKitRecordSchema.containerIdentifier) {
        self.containerIdentifier = containerIdentifier
    }

    /// Safely checks whether the signed app bundle includes the CloudKit entitlement
    /// BEFORE instantiating CKContainer (which raises an ObjC NSException if unentitled).
    public func hasCloudKitEntitlement() -> Bool {
        if let profileURL = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
           let data = try? Data(contentsOf: profileURL),
           let text = String(data: data, encoding: .isoLatin1) {
            return text.contains("com.apple.developer.icloud-services") &&
                   text.contains(containerIdentifier)
        }
        // On Simulator / macOS-built test host without embedded.mobileprovision, check ubiquity token.
        return FileManager.default.ubiquityIdentityToken != nil &&
               Bundle.main.object(forInfoDictionaryKey: "RunUntilCloudKitProvisioned") as? Bool == true
    }

    public func syncNow(
        enabled: Bool,
        localPayload: CloudKitSyncPayload,
        onMerged: @escaping @MainActor (
            _ bookmarks: [BrowserBookmark],
            _ history: [HistoryEntry],
            _ remoteTabs: [SyncedTabSnapshot],
            _ searchEngine: EUSearchEngine?,
            _ block3P: Bool?,
            _ httpsFirst: Bool?
        ) -> Void
    ) async {
        guard enabled else {
            state = .disabled
            return
        }
        guard hasCloudKitEntitlement() else {
            state = .awaitingEntitlement
            return
        }

        state = .syncing
        let container = CKContainer(identifier: containerIdentifier)
        do {
            let status = try await container.accountStatus()
            guard status == .available else {
                state = .noICloudAccount
                return
            }

            let db = container.privateCloudDatabase
            _ = try await db.modifyRecordZones(
                saving: [CKRecordZone(zoneID: CloudKitRecordSchema.zoneID)],
                deleting: []
            )

            // 1. Push local records (non-private tabs only!)
            var recordsToSave: [CKRecord] = []
            recordsToSave.append(contentsOf: localPayload.bookmarks.map(CloudKitRecordSchema.record(from:)))
            recordsToSave.append(contentsOf: localPayload.history.prefix(100).map(CloudKitRecordSchema.record(from:)))
            recordsToSave.append(contentsOf: localPayload.openTabs.map(CloudKitRecordSchema.record(from:)))
            recordsToSave.append(CloudKitRecordSchema.prefsRecord(
                searchEngine: localPayload.searchEngine,
                block3P: localPayload.blockThirdPartyCookies,
                httpsFirst: localPayload.httpsFirst
            ))
            let recordIDsToDelete = localPayload.deletedBookmarkIDs.map {
                CKRecord.ID(recordName: "bm-\($0.uuidString)", zoneID: CloudKitRecordSchema.zoneID)
            }

            _ = try await db.modifyRecords(
                saving: recordsToSave,
                deleting: recordIDsToDelete,
                savePolicy: .changedKeys,
                atomically: false
            )

            // 2. Pull incremental zone changes from Private DB
            let pulled = try await fetchZoneChanges(in: db)

            let mergedBookmarks = CloudKitMergeEngine.mergeBookmarks(
                local: localPayload.bookmarks,
                remote: pulled.bookmarks,
                deletedIDs: localPayload.deletedBookmarkIDs.union(pulled.deletedBookmarkIDs)
            )
            let mergedHistory = CloudKitMergeEngine.mergeHistory(
                local: localPayload.history,
                remote: pulled.history
            )
            let otherTabs = pulled.openTabs
                .filter { $0.deviceName != currentDeviceName }
                .sorted(by: { $0.updatedAt > $1.updatedAt })

            self.remoteDeviceTabs = otherTabs
            onMerged(
                mergedBookmarks,
                mergedHistory,
                otherTabs,
                pulled.searchEngine,
                pulled.blockThirdPartyCookies,
                pulled.httpsFirst
            )
            state = .synced(Date())
        } catch {
            state = .error(error.localizedDescription)
        }
    }

    private struct ZonePullResult {
        var bookmarks: [BrowserBookmark] = []
        var deletedBookmarkIDs: Set<UUID> = []
        var history: [HistoryEntry] = []
        var openTabs: [SyncedTabSnapshot] = []
        var searchEngine: EUSearchEngine?
        var blockThirdPartyCookies: Bool?
        var httpsFirst: Bool?
    }

    private func fetchZoneChanges(in db: CKDatabase) async throws -> ZonePullResult {
        let prevToken: CKServerChangeToken? = {
            guard let data = UserDefaults.standard.data(forKey: Self.changeTokenKey) else { return nil }
            return try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: data)
        }()

        return try await withCheckedThrowingContinuation { cont in
            var result = ZonePullResult()
            let zoneCfg = CKFetchRecordZoneChangesOperation.ZoneConfiguration()
            zoneCfg.previousServerChangeToken = prevToken

            let op = CKFetchRecordZoneChangesOperation(
                recordZoneIDs: [CloudKitRecordSchema.zoneID],
                configurationsByRecordZoneID: [CloudKitRecordSchema.zoneID: zoneCfg]
            )
            op.recordWasChangedBlock = { _, recordResult in
                guard case .success(let rec) = recordResult else { return }
                switch rec.recordType {
                case CloudKitRecordSchema.bookmarkType:
                    if let bm = CloudKitRecordSchema.bookmark(from: rec) { result.bookmarks.append(bm) }
                case CloudKitRecordSchema.historyType:
                    if let h = CloudKitRecordSchema.historyEntry(from: rec) { result.history.append(h) }
                case CloudKitRecordSchema.openTabType:
                    if let t = CloudKitRecordSchema.openTab(from: rec) { result.openTabs.append(t) }
                case CloudKitRecordSchema.prefsType:
                    if let raw = rec["searchEngine"] as? String { result.searchEngine = EUSearchEngine(rawValue: raw) }
                    if let b3p = rec["blockThirdPartyCookies"] as? Int { result.blockThirdPartyCookies = (b3p != 0) }
                    if let hf = rec["httpsFirst"] as? Int { result.httpsFirst = (hf != 0) }
                default:
                    break
                }
            }
            op.recordWithIDWasDeletedBlock = { recordID, _ in
                if recordID.recordName.hasPrefix("bm-"),
                   let uuid = UUID(uuidString: String(recordID.recordName.dropFirst(3))) {
                    result.deletedBookmarkIDs.insert(uuid)
                }
            }
            op.recordZoneChangeTokensUpdatedBlock = { _, token, _ in
                if let token, let data = try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true) {
                    UserDefaults.standard.set(data, forKey: Self.changeTokenKey)
                }
            }
            op.fetchRecordZoneChangesResultBlock = { opResult in
                switch opResult {
                case .success:
                    cont.resume(returning: result)
                case .failure(let err):
                    cont.resume(throwing: err)
                }
            }
            db.add(op)
        }
    }
}
