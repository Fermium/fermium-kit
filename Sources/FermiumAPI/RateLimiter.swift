#if os(macOS)
import Foundation
import os

public final class RateLimiter: Sendable {
    private struct Windows {
        var all: [ContinuousClock.Instant] = []
        var named: [String: [ContinuousClock.Instant]] = [:]
    }

    private let limits: APILimits
    private let clock: @Sendable () -> ContinuousClock.Instant
    private let lock = OSAllocatedUnfairLock(initialState: Windows())

    public init(limits: APILimits, clock: @escaping @Sendable () -> ContinuousClock.Instant = { ContinuousClock.now }) {
        self.limits = limits
        self.clock = clock
    }

    public func admit(bucket: String? = nil) -> Int? {
        let now = clock()
        return lock.withLock { s in
            s.all.removeAll { now - $0 > .seconds(60) }
            for key in s.named.keys { s.named[key]?.removeAll { now - $0 > .seconds(60) } }
            if s.all.count >= limits.requestsPerMinute { return Self.wait(s.all, now) }
            if let bucket, let limit = limits.buckets[bucket], let window = s.named[bucket], window.count >= limit { return Self.wait(window, now) }
            s.all.append(now)
            if let bucket, limits.buckets[bucket] != nil { s.named[bucket, default: []].append(now) }
            return nil
        }
    }

    private static func wait(_ window: [ContinuousClock.Instant], _ now: ContinuousClock.Instant) -> Int {
        guard let oldest = window.first else { return 1 }
        return max(1, Int(((oldest + .seconds(60)) - now).components.seconds) + 1)
    }
}
#endif
