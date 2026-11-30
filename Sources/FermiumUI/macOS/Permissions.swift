#if os(macOS)
import AVFoundation
import ApplicationServices
import CoreGraphics
import Foundation

public enum Permissions {
    public static func accessibility(prompt: Bool) -> Access {
        let trusted: Bool
        if prompt {
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            trusted = AXIsProcessTrustedWithOptions(options)
        } else {
            trusted = AXIsProcessTrusted()
        }
        return trusted ? .granted : .denied
    }

    public static func camera() -> Access {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: .granted
        case .notDetermined: .notAsked
        default: .denied
        }
    }

    public static var screenRecordingHere: Bool { CGPreflightScreenCaptureAccess() }

    public static let screenCheckArgument = "--screen-access-check"

    public static func screenRecordingFreshCheck(executable: URL? = Bundle.main.executableURL,
                                                 argument: String = screenCheckArgument) async -> Bool {
        guard let executable else { return screenRecordingHere }
        return await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = executable
            process.arguments = [argument]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus == 0) }
            do {
                try process.run()
            } catch {
                continuation.resume(returning: screenRecordingHere)
            }
        }
    }
}
#endif
