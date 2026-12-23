import Testing
@testable import NicheCore

struct DownloadOnlyPageTests {
    @Test func aTabThatOnlyDownloadedAFileCloses() {
        #expect(DownloadOnlyPage.closes(hadPage: false, isKept: false))
    }

    @Test func aPageOrAPinnedTabStays() {
        #expect(!DownloadOnlyPage.closes(hadPage: true, isKept: false))
        #expect(!DownloadOnlyPage.closes(hadPage: false, isKept: true))
    }
}
