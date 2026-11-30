#if os(macOS)
import AppKit
import FermiumUI
import Sparkle

@MainActor
public final class SparkleUpdater: NSObject, UpdateControls, SPUStandardUserDriverDelegate {
    private var controller: SPUStandardUpdaterController!

    public init(live: Bool) {
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: live, updaterDelegate: nil, userDriverDelegate: self)
    }

    public var updater: SPUUpdater { controller.updater }

    public var checksAutomatically: Bool {
        get { updater.automaticallyChecksForUpdates }
        set { updater.automaticallyChecksForUpdates = newValue }
    }

    public var installsAutomatically: Bool {
        get { updater.automaticallyDownloadsUpdates }
        set { updater.automaticallyDownloadsUpdates = newValue }
    }

    public func checkForUpdates() {
        NSApp.activate()
        controller.checkForUpdates(nil)
    }

    nonisolated public var supportsGentleScheduledUpdateReminders: Bool { true }

    nonisolated public func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem,
                                                                      state: SPUUserUpdateState) {
        MainActor.assumeIsolated { NSApp.activate() }
    }
}
#endif
