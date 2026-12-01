import Foundation

/// Decisions around safe downloads, held-download UI, and user-facing copy.
///
/// Option A (Privacy-First): Niche keeps Google Safe Browsing disabled (`safebrowsing.enabled = false`)
/// so download metadata never leaves the Mac. Without Safe Browsing, Chromium falls back to
/// `DOWNLOAD_DANGER_TYPE_DANGEROUS_FILE` (`DownloadDanger.file`) for ordinary macOS installers
/// like `.dmg` and `.pkg`, which macOS Gatekeeper / Quarantine / XProtect already verify.
/// Auto-keeping `.file` when Safe Browsing is off eliminates those false-positive warnings while
/// preserving warnings for insecure HTTP downloads, uncommon/unwanted/known-bad flags, and
/// policy blocks.
public enum DownloadSafetyPolicy {
    /// Whether Niche should immediately keep a held download without interrupting the user.
    public static func shouldAutoKeep(danger: DownloadDanger, safeBrowsingEnabled: Bool) -> Bool {
        danger == .file && !safeBrowsingEnabled
    }

    /// Whether a download row must keep its decision buttons visible even without hover.
    public static func alwaysShowsActions(for state: DownloadRow.State) -> Bool {
        if case .held = state { return true }
        return false
    }

    /// Whether the downloads tray must stay open instead of auto-closing after `attentionTime`.
    public static func preventsAutoClose(hasHeldDownload: Bool) -> Bool {
        hasHeldDownload
    }

    /// Clear toast headline when the sidebar is hidden and a download is held for a decision.
    public static func heldToastTitle(fileName: String, danger: DownloadDanger) -> String {
        switch danger {
        case .insecure:
            return "Insecure download: “\(fileName)”"
        case .uncommon:
            return "Uncommon download: “\(fileName)”"
        case .url, .content, .host:
            return "Potentially harmful download: “\(fileName)”"
        case .file, .unwanted, .policy, .other:
            return "Download paused: “\(fileName)”"
        }
    }

    /// Confirmation body for keeping a known-bad download; never claims Safe Browsing checked
    /// the file when Safe Browsing is disabled.
    public static func confirmKeepMessage(safeBrowsingEnabled: Bool) -> String {
        if safeBrowsingEnabled {
            return "Safe Browsing knows this file to be dangerous. It can harm your Mac or steal your information."
        }
        return "This download was flagged as potentially dangerous. Opening it could harm your Mac or compromise your data."
    }
}

/// Pure FIFO queue for per-window permission prompts so concurrent site requests (e.g. camera,
/// microphone, notifications) present one after another instead of aborting and permanently
/// denying the overlapping request.
public struct PermissionPromptQueue<Item: Equatable>: Sendable where Item: Sendable {
    public enum EnqueueResult: Equatable, Sendable {
        case presentNow(Item)
        case queued
    }

    private(set) public var isPresenting = false
    private var pending: [Item] = []

    public init() {}

    public var pendingCount: Int { pending.count }

    public mutating func enqueue(_ item: Item) -> EnqueueResult {
        if !isPresenting {
            isPresenting = true
            return .presentNow(item)
        }
        pending.append(item)
        return .queued
    }

    public mutating func finishCurrent() -> Item? {
        if pending.isEmpty {
            isPresenting = false
            return nil
        }
        return pending.removeFirst()
    }

    public mutating func drainPending() -> [Item] {
        let items = pending
        pending.removeAll()
        return items
    }
}

/// Order of files `JSONStore` tries when loading state, falling back to `<name>.bak` when the
/// primary file is missing or unreadable.
public enum JSONBackupRecovery {
    public enum Source: Equatable, Sendable {
        case primary
        case backup
    }

    public static func sources(primaryExists: Bool, backupExists: Bool) -> [Source] {
        var result: [Source] = []
        if primaryExists { result.append(.primary) }
        if backupExists { result.append(.backup) }
        return result
    }
}

/// Resolves where a new folder combining tabs should be inserted so a folder is never placed
/// inside a split container (which would corrupt the sidebar tree).
public enum FolderParentResolution {
    public struct Placement: Equatable, Sendable {
        public let parentID: UUID
        public let index: Int?
    }

    public static func resolve(
        targetID: UUID,
        targetParentID: UUID,
        targetIndexInParent: Int?,
        parentIsSplit: Bool,
        splitParentID: UUID?,
        splitIndexInParent: Int?,
        inPinned: Bool,
        pinnedContainerID: UUID
    ) -> Placement {
        guard inPinned else {
            return Placement(parentID: pinnedContainerID, index: nil)
        }
        if parentIsSplit, let splitParentID {
            return Placement(parentID: splitParentID, index: splitIndexInParent)
        }
        return Placement(parentID: targetParentID, index: targetIndexInParent)
    }
}
