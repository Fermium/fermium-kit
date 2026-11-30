#if os(macOS)
import Foundation
import Observation
import ServiceManagement

@MainActor @Observable
public final class LoginItem {
    public private(set) var isOn = false
    public private(set) var needsApproval = false
    public var lastError: String?
    @ObservationIgnored private let live: Bool

    public init(live: Bool = true) {
        self.live = live
        refresh()
    }

    public func refresh() {
        guard live else { return }
        let status = SMAppService.mainApp.status
        isOn = status == .enabled || status == .requiresApproval
        needsApproval = status == .requiresApproval
    }

    public func set(_ on: Bool) {
        guard live else {
            isOn = on
            return
        }
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
        refresh()
    }
}
#endif
