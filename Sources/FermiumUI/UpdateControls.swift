@MainActor
public protocol UpdateControls: AnyObject {
    var checksAutomatically: Bool { get set }
    var installsAutomatically: Bool { get set }
    func checkForUpdates()
}
