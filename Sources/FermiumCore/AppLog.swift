import Foundation
import os

public enum AppLog {
    private struct State {
        var identity: AppIdentity?
        var paths: AppPaths?
        var categories: [String: Logger] = [:]
    }

    private static let state = OSAllocatedUnfairLock(initialState: State())
    private static let queue = DispatchQueue(label: "fermium.applog.file")
    private static let maxFileBytes = 2_000_000

    public static func configure(identity: AppIdentity, categories: [String], paths: AppPaths? = nil) {
        let loggers = Dictionary(categories.map { ($0, Logger(subsystem: identity.bundleID, category: $0)) }, uniquingKeysWith: { first, _ in first })
        state.withLock {
            $0.identity = identity
            $0.paths = paths
            $0.categories = loggers
        }
    }

    public static func debug(_ category: String, _ message: @autoclosure () -> String) { write("DEBUG", category, message()) }
    public static func info(_ category: String, _ message: @autoclosure () -> String) { write("INFO ", category, message()) }
    public static func warning(_ category: String, _ message: @autoclosure () -> String) { write("WARN ", category, message()) }
    public static func error(_ category: String, _ message: @autoclosure () -> String) { write("ERROR", category, message()) }

    public static func flush() { queue.sync {} }

    private static func write(_ level: String, _ category: String, _ message: String) {
        let snapshot = state.withLock { s -> (AppIdentity, AppPaths?, Logger)? in
            guard let identity = s.identity else { return nil }
            let logger = s.categories[category] ?? Logger(subsystem: identity.bundleID, category: category)
            return (identity, s.paths, logger)
        }
        guard let (identity, configuredPaths, logger) = snapshot else { return }
        switch level {
        case "DEBUG": logger.debug("\(message, privacy: .public)")
        case "WARN ": logger.warning("\(message, privacy: .public)")
        case "ERROR": logger.error("\(message, privacy: .public)")
        default: logger.notice("\(message, privacy: .public)")
        }
        let date = Date()
        let paths = configuredPaths ?? AppPaths(identity: identity, envPrefix: identity.folderName.uppercased().filter { $0.isLetter || $0.isNumber })
        queue.async {
            append("\(stamp(date))  \(level)  \(category.padding(toLength: 6, withPad: " ", startingAt: 0))  \(message)\n", paths: paths)
        }
    }

    private static func append(_ line: String, paths: AppPaths) {
        let url = paths.logFile
        try? FileManager.default.createDirectory(at: paths.logs, withIntermediateDirectories: true)
        if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > maxFileBytes {
            let old = url.deletingPathExtension().appendingPathExtension("1.log")
            try? FileManager.default.removeItem(at: old)
            try? FileManager.default.moveItem(at: url, to: old)
        }
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(Data(line.utf8))
            try? handle.close()
        } else {
            try? Data(line.utf8).write(to: url)
        }
    }

    private static func stamp(_ date: Date) -> String {
        date.formatted(Date.VerbatimFormatStyle(
            format: "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits):\(second: .twoDigits).\(secondFraction: .fractional(3))",
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: .current,
            calendar: Calendar(identifier: .gregorian)
        ))
    }
}
