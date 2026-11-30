#if os(macOS)
import FermiumUI
import Testing
@testable import FermiumUpdates

@MainActor
@Suite struct SparkleUpdaterTests {
    @Test func constructsWithoutStarting() {
        let updater = SparkleUpdater(live: false)
        let controls: UpdateControls = updater
        #expect(controls is SparkleUpdater)
    }
}
#endif
