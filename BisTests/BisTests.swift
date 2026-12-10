import Testing
@testable import Bis

@MainActor
struct BisTests {
    @Test func homeScreenTitleIsBis() {
        #expect(ContentView.title == "Bis")
    }
}
