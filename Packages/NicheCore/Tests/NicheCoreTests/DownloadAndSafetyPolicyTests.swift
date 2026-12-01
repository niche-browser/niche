import Foundation
import Testing
@testable import NicheCore

struct DownloadAndSafetyPolicyTests {
    @Test func optionASuppressesFileTypeFallbackOnlyWhenSafeBrowsingIsOff() {
        #expect(DownloadSafetyPolicy.shouldAutoKeep(danger: .file, safeBrowsingEnabled: false))
        #expect(!DownloadSafetyPolicy.shouldAutoKeep(danger: .file, safeBrowsingEnabled: true))
        for danger: DownloadDanger in [.insecure, .uncommon, .unwanted, .url, .content, .host, .policy, .other] {
            #expect(!DownloadSafetyPolicy.shouldAutoKeep(danger: danger, safeBrowsingEnabled: false))
            #expect(!DownloadSafetyPolicy.shouldAutoKeep(danger: danger, safeBrowsingEnabled: true))
        }
    }

    @Test func heldDownloadsAlwaysShowActionsAndPreventTrayAutoClose() {
        #expect(DownloadSafetyPolicy.alwaysShowsActions(for: .held(.insecure)))
        #expect(DownloadSafetyPolicy.alwaysShowsActions(for: .held(.uncommon)))
        #expect(!DownloadSafetyPolicy.alwaysShowsActions(for: .downloading(received: 10, total: 100, bytesPerSecond: 10)))
        #expect(!DownloadSafetyPolicy.alwaysShowsActions(for: .paused(received: 10, total: 100)))
        #expect(!DownloadSafetyPolicy.alwaysShowsActions(for: .failed))
        #expect(!DownloadSafetyPolicy.alwaysShowsActions(for: .cancelled))
        #expect(!DownloadSafetyPolicy.alwaysShowsActions(for: .blocked(.policy)))
        #expect(!DownloadSafetyPolicy.alwaysShowsActions(for: .finished(at: Date(timeIntervalSince1970: 0))))

        #expect(DownloadSafetyPolicy.preventsAutoClose(hasHeldDownload: true))
        #expect(!DownloadSafetyPolicy.preventsAutoClose(hasHeldDownload: false))
    }

    @Test func heldDownloadCopyExplainsReasonClearlyAndNeverMisstatesSafeBrowsing() {
        #expect(DownloadSafetyPolicy.heldToastTitle(fileName: "App.dmg", danger: .insecure) == "Insecure download: “App.dmg”")
        #expect(DownloadSafetyPolicy.heldToastTitle(fileName: "App.dmg", danger: .uncommon) == "Uncommon download: “App.dmg”")
        #expect(DownloadSafetyPolicy.heldToastTitle(fileName: "App.dmg", danger: .url) == "Potentially harmful download: “App.dmg”")
        #expect(DownloadSafetyPolicy.heldToastTitle(fileName: "App.dmg", danger: .content) == "Potentially harmful download: “App.dmg”")
        #expect(DownloadSafetyPolicy.heldToastTitle(fileName: "App.dmg", danger: .host) == "Potentially harmful download: “App.dmg”")
        #expect(DownloadSafetyPolicy.heldToastTitle(fileName: "App.dmg", danger: .unwanted) == "Download paused: “App.dmg”")
        #expect(!DownloadSafetyPolicy.heldToastTitle(fileName: "App.dmg", danger: .other).contains("waiting for you"))

        let offMsg = DownloadSafetyPolicy.confirmKeepMessage(safeBrowsingEnabled: false)
        #expect(!offMsg.contains("Safe Browsing"))
        #expect(offMsg.contains("harm your Mac"))

        let onMsg = DownloadSafetyPolicy.confirmKeepMessage(safeBrowsingEnabled: true)
        #expect(onMsg.contains("Safe Browsing"))
    }

    @Test func permissionPromptQueueSerializesConcurrentRequestsFIFO() {
        var queue = PermissionPromptQueue<String>()
        #expect(queue.enqueue("camera") == .presentNow("camera"))
        #expect(queue.enqueue("mic") == .queued)
        #expect(queue.enqueue("notifications") == .queued)
        #expect(queue.isPresenting)
        #expect(queue.pendingCount == 2)

        #expect(queue.finishCurrent() == "mic")
        #expect(queue.isPresenting)
        #expect(queue.pendingCount == 1)

        #expect(queue.finishCurrent() == "notifications")
        #expect(queue.isPresenting)
        #expect(queue.pendingCount == 0)

        #expect(queue.finishCurrent() == nil)
        #expect(!queue.isPresenting)
    }

    @Test func permissionPromptQueueDrainsPendingWhenWindowCloses() {
        var queue = PermissionPromptQueue<Int>()
        _ = queue.enqueue(1)
        _ = queue.enqueue(2)
        _ = queue.enqueue(3)
        let drained = queue.drainPending()
        #expect(drained == [2, 3])
        #expect(queue.pendingCount == 0)
        #expect(queue.finishCurrent() == nil)
        #expect(!queue.isPresenting)
    }

    @Test func jsonBackupRecoveryTriesPrimaryThenBackup() {
        #expect(JSONBackupRecovery.sources(primaryExists: true, backupExists: true) == [.primary, .backup])
        #expect(JSONBackupRecovery.sources(primaryExists: true, backupExists: false) == [.primary])
        #expect(JSONBackupRecovery.sources(primaryExists: false, backupExists: true) == [.backup])
        #expect(JSONBackupRecovery.sources(primaryExists: false, backupExists: false) == [])
    }

    @Test func folderParentResolutionLiftsOutOfSplitContainer() {
        let pinnedID = UUID()
        let splitID = UUID()
        let folderID = UUID()
        let tabA = UUID()
        let tabB = UUID()

        // Target tab is inside a pinned split whose parent is pinnedID at index 1.
        let lifted = FolderParentResolution.resolve(
            targetID: tabA,
            targetParentID: splitID,
            targetIndexInParent: 0,
            parentIsSplit: true,
            splitParentID: pinnedID,
            splitIndexInParent: 1,
            inPinned: true,
            pinnedContainerID: pinnedID
        )
        #expect(lifted.parentID == pinnedID)
        #expect(lifted.index == 1)

        // Target tab is inside a regular pinned folder at index 2.
        let regular = FolderParentResolution.resolve(
            targetID: tabB,
            targetParentID: folderID,
            targetIndexInParent: 2,
            parentIsSplit: false,
            splitParentID: nil,
            splitIndexInParent: nil,
            inPinned: true,
            pinnedContainerID: pinnedID
        )
        #expect(regular.parentID == folderID)
        #expect(regular.index == 2)

        // Target tab is in Today (even if inside a Today split) -> appends to pinnedContainerID.
        let today = FolderParentResolution.resolve(
            targetID: tabA,
            targetParentID: splitID,
            targetIndexInParent: 0,
            parentIsSplit: true,
            splitParentID: UUID(),
            splitIndexInParent: 0,
            inPinned: false,
            pinnedContainerID: pinnedID
        )
        #expect(today.parentID == pinnedID)
        #expect(today.index == nil)
    }
}
