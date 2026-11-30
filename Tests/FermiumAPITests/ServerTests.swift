import FermiumAPI
import FermiumCore
import Foundation
import Testing

private func run(_ body: (Harness) async throws -> Void, limits: APILimits? = nil) async throws {
    let h = try Harness(limits: limits)
    try await h.start()
    do {
        try await body(h)
    } catch {
        await h.stop()
        throw error
    }
    await h.stop()
}

@Suite(.serialized) enum ServerTests {
    struct ServerSuccessTests {
        @Test func successShapes() async throws {
            try await run { h in
                let health = await h.exchange(h.get("/v1/health"))
                #expect(health.status == 200)
                #expect(health.header("Content-Type") == "application/json; charset=utf-8")
                #expect(health.header("Cache-Control") == "no-store")
                #expect(health.header("X-Content-Type-Options") == "nosniff")
                #expect(health.text == "{\n  \"status\" : \"ok\"\n}\n")

                let raw = await h.exchange(h.post("/v1/print", body: SampleAPI.pdf, type: "application/pdf"))
                #expect(raw.status == 200)
                #expect(raw.text == "{\n  \"bytes\" : \(SampleAPI.pdf.count)\n}\n")

                let boundary = "SampleBoundary"
                var form = Data()
                form.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"note\"\r\n\r\nhello\r\n".utf8))
                form.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"a.pdf\"\r\nContent-Type: application/pdf\r\n\r\n".utf8))
                form.append(SampleAPI.pdf)
                form.append(Data("\r\n--\(boundary)--\r\n".utf8))
                let multipart = await h.exchange(h.post("/v1/print", body: form, type: "multipart/form-data; boundary=\(boundary)"))
                #expect(multipart.status == 200)
                #expect(multipart.text == "{\n  \"field\" : \"hello\",\n  \"parts\" : 2\n}\n")

                let broken = await h.exchange(h.post("/v1/print", body: Data("nonsense".utf8), type: "multipart/form-data; boundary=\(boundary)"))
                #expect(broken.status == 400)
                #expect(broken.text.contains("bad_multipart"))

                let png = await h.exchange(h.get("/v1/previews/a%20b"))
                #expect(png.status == 200)
                #expect(png.header("Content-Type") == "image/png")
                #expect(png.header("X-Name") == "a b")
                #expect(Array(png.body) == SampleAPI.pngSignature)
            }
        }

        @Test func hostAndRouteLeniency() async throws {
            try await run { h in
                var request = h.get("/v1/health")
                request.host = "localhost:\(h.port)"
                #expect(await h.exchange(request).status == 200)
                #expect(await h.exchange(h.get("/v1/health/")).status == 200)
                #expect(await h.exchange(RawRequest(method: "GET", path: "/v1/health", headers: [("Authorization", "bearer \(h.token)")])).status == 200)
                #expect(await h.exchange(h.get("/v1/open", authorised: false)).status == 200)
                #expect(await h.exchange(RawRequest(method: "GET", path: "/v1/open", headers: [("Authorization", "Bearer wrong")])).status == 200)
            }
        }
    }

    struct ServerGuardTests {
        @Test func tokenRefusals() async throws {
            try await run { h in
                var r = try await h.matches("guard-v1-missing-token", h.get("/v1/health", authorised: false))
                #expect(r.header("WWW-Authenticate") == "Bearer realm=\"Peel Good Inc.\"")
                r = try await h.matches("guard-v1-wrong-token", RawRequest(method: "GET", path: "/v1/health", headers: [("Authorization", "Bearer not-the-token")]))
                #expect(r.status == 401)
                r = try await h.matches("guard-v1-wrong-scheme", RawRequest(method: "GET", path: "/v1/health", headers: [("Authorization", "Basic \(h.token)")]))
                #expect(r.status == 401)
            }
        }

        @Test func hostRefusals() async throws {
            try await run { h in
                var request = h.get("/v1/health")
                request.host = "evil.example:\(h.port)"
                _ = try await h.matches("guard-bad-host-name", request)
                request.host = "127.0.0.1:1"
                _ = try await h.matches("guard-bad-host-port", request)
                request.host = "127.0.0.1"
                _ = try await h.matches("guard-bad-host-no-port", request)
                request = h.get("/", authorised: false)
                request.host = "evil.example"
                let r = try await h.matches("guard-bad-host-docs", request)
                #expect(r.status == 403)
            }
        }

        @Test func originRefusals() async throws {
            try await run { h in
                var r = try await h.matches("guard-v1-bad-origin", h.get("/v1/health", headers: [("Origin", "http://evil.example")]))
                #expect(r.status == 403)
                r = try await h.matches("guard-v1-bad-origin-before-token", h.get("/v1/health", authorised: false, headers: [("Origin", "http://evil.example")]))
                #expect(r.status == 403)
                let local = await h.exchange(h.get("/v1/health", headers: [("Origin", "http://localhost:\(h.port)")]))
                #expect(local.status == 403)
            }
        }

        @Test func unknownRoutesAndMethods() async throws {
            try await run { h in
                var r = try await h.matches("guard-unknown-route", h.get("/nothing-here"))
                #expect(r.status == 404)
                r = try await h.matches("guard-unknown-route-no-token", h.get("/nothing-here", authorised: false))
                #expect(r.status == 404)
                r = try await h.matches("guard-unknown-v1-route", h.get("/v1/nothing"))
                #expect(r.status == 404)
                r = try await h.matches("guard-unknown-v1-route-no-token", h.get("/v1/nothing", authorised: false))
                #expect(r.status == 401)
                r = try await h.matches("route-missing-v1-root", h.get("/v1"))
                #expect(r.status == 404)
                r = try await h.matches("guard-wrong-method-v1", RawRequest(method: "DELETE", path: "/v1/health", headers: h.auth()))
                #expect(r.status == 405)
                r = try await h.matches("guard-wrong-method-docs", RawRequest(method: "POST", path: "/", headers: [], body: Data()))
                #expect(r.status == 405)
                r = try await h.matches("guard-wrong-method-openapi", RawRequest(method: "PUT", path: "/openapi.json", headers: [], body: Data()))
                #expect(r.status == 405)
            }
        }

        @Test func oversizeBody() async throws {
            try await run { h in
                let huge = Data(repeating: 0x78, count: 64 * 1024 * 1024 + 1)
                let r = try await h.matches("guard-v1-body-too-large", h.post("/v1/print", body: huge, type: "application/pdf"))
                #expect(r.status == 413)
            }
        }

        @Test func smallLimitIsConfigurable() async throws {
            try await run({ h in
                let r = await h.exchange(h.post("/v1/print", body: Data(repeating: 0x78, count: 2048), type: "application/pdf"))
                #expect(r.status == 413)
                #expect(r.text.contains("Requests can be at most 0 MB."))
                #expect(await h.exchange(h.post("/v1/print", body: Data(repeating: 0x78, count: 1024), type: "application/pdf")).status == 200)
            }, limits: APILimits(maxBodyBytes: 1024, requestsPerMinute: 120, buckets: ["print": 30]))
        }
    }

    struct ServerRateLimitTests {
        @Test func globalLimit() async throws {
            try await run { h in
                for i in 0..<120 {
                    #expect(await h.exchange(h.get("/v1/health")).status == 200, "request \(i + 1)")
                }
                let r = try await h.matches("ratelimit-requests-429", h.get("/v1/health"))
                #expect(r.status == 429)
                #expect((50...60).contains(Int(r.header("Retry-After") ?? "") ?? 0))
                #expect(await h.exchange(h.get("/v1/previews/x")).status == 429)
                #expect(await h.exchange(h.get("/openapi.json", authorised: false)).status == 200)
                let unauthorised = try await h.matches("ratelimit-unauthorised-not-counted", h.get("/v1/health", authorised: false))
                #expect(unauthorised.status == 401)
            }
        }

        @Test func bucketLimit() async throws {
            try await run { h in
                for i in 0..<30 {
                    #expect(await h.exchange(h.post("/v1/print", body: SampleAPI.pdf, type: "application/pdf")).status == 200, "print \(i + 1)")
                }
                let r = try await h.matches("ratelimit-prints-429", h.post("/v1/print", body: SampleAPI.pdf, type: "application/pdf"))
                #expect(r.status == 429)
                #expect((50...60).contains(Int(r.header("Retry-After") ?? "") ?? 0))
                #expect(await h.exchange(h.get("/v1/health")).status == 200)
            }
        }
    }

    struct ServerDocsAndSwitchTests {
        @Test func docsAndOpenAPIAreServed() async throws {
            try await run { h in
                let description = SampleAPI.description
                let openapi = await h.exchange(h.get("/openapi.json", authorised: false))
                #expect(openapi.status == 200)
                #expect(openapi.header("Content-Type") == "application/json; charset=utf-8")
                #expect(openapi.body == description.openAPIJSON(port: h.port))
                let page = await h.exchange(h.get("/", authorised: false))
                #expect(page.status == 200)
                #expect(page.header("Content-Type") == "text/html; charset=utf-8")
                #expect(page.text == description.docsHTML(port: h.port, theme: .paper, intro: SampleAPI.intro(port: h.port)))
                _ = try await h.matches("docs-head-page", RawRequest(method: "HEAD", path: "/"), mode: .headersOnly)
                _ = try await h.matches("docs-head-openapi", RawRequest(method: "HEAD", path: "/openapi.json"), mode: .headersOnly)
            }
        }

        @Test func peelGoodDescriptionServesItsGoldenFiles() async throws {
            let h = try Harness(description: PeelGoodSample.description, docs: APIDocs(theme: .paper, intro: PeelGoodSample.intro))
            try await h.start()
            let openapi = await h.exchange(h.get("/openapi.json", authorised: false))
            let page = await h.exchange(h.get("/", authorised: false))
            await h.stop()
            let port = "127.0.0.1:\(h.port)"
            let fixed = "127.0.0.1:47311"
            let gotJSON = openapi.text.replacingOccurrences(of: port, with: fixed)
            let gotPage = page.text.replacingOccurrences(of: port, with: fixed)
            let wantJSON = try fixture("peelgood-openapi.json")
            let wantPage = try fixture("peelgood-docs.html")
            #expect(firstDifference(gotJSON, wantJSON) == nil, "\(firstDifference(gotJSON, wantJSON) ?? "")")
            #expect(firstDifference(gotPage, wantPage) == nil, "\(firstDifference(gotPage, wantPage) ?? "")")
        }

        @Test func httpOffRefusesEverythingButKeepsState() async throws {
            try await run { h in
                h.server.state.update { $0.http = false }
                var r = try await h.matches("switch-http-off-v1", h.get("/v1/health"))
                #expect(r.status == 404)
                r = try await h.matches("switch-http-off-docs", h.get("/", authorised: false))
                #expect(r.status == 404)
                r = try await h.matches("switch-http-off-openapi", h.get("/openapi.json", authorised: false))
                #expect(r.status == 404)
                h.server.state.update { $0.http = true }
                #expect(await h.exchange(h.get("/v1/health")).status == 200)
            }
        }

        @Test func tokenRotationSwitchesLive() async throws {
            try await run { h in
                let old = h.token
                let new = h.server.rotateToken()
                #expect(new != old)
                #expect(await h.exchange(RawRequest(method: "GET", path: "/v1/health", headers: [("Authorization", "Bearer \(old)")])).status == 401)
                #expect(await h.exchange(RawRequest(method: "GET", path: "/v1/health", headers: [("Authorization", "Bearer \(new)")])).status == 200)
                #expect(h.server.configuration.tokenStore.load() == new)
            }
        }

        @Test func stateStartsFromConfiguration() async throws {
            try await run { h in
                let s = h.server.state.snapshot
                #expect(s.http)
                #expect(!s.mcp)
                #expect(s.port == h.port)
                #expect(s.token.count == 64)
            }
        }

        @Test func requestsAreLogged() async throws {
            let support = FileManager.default.temporaryDirectory.appendingPathComponent("fermium-log-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: support) }
            let paths = AppPaths(identity: SampleAPI.identity, envPrefix: "SAMPLE", libraryRoot: support)
            AppLog.configure(identity: SampleAPI.identity, categories: ["api"], paths: paths)
            try await run { h in
                _ = await h.exchange(h.get("/v1/health"))
                _ = await h.exchange(h.get("/v1/nothing"))
            }
            AppLog.flush()
            let log = try String(contentsOf: paths.logFile, encoding: .utf8)
            #expect(log.range(of: #"api\s+GET /v1/health 200 \d+ ms\n"#, options: .regularExpression) != nil)
            #expect(log.range(of: #"GET /v1/nothing 404 \d+ ms \(no_endpoint\)"#, options: .regularExpression) != nil)
        }
    }

    struct ServerPartsTests {
        @Test func rateLimiterSlidesAndCountsBuckets() {
            let clock = ClockBox()
            let limiter = RateLimiter(limits: APILimits(maxBodyBytes: 1, requestsPerMinute: 5, buckets: ["print": 2]), clock: { clock.now })
            #expect(limiter.admit(bucket: "print") == nil)
            #expect(limiter.admit(bucket: "print") == nil)
            #expect(limiter.admit(bucket: "print") != nil)
            #expect(limiter.admit(bucket: nil) == nil)
            #expect(limiter.admit(bucket: "other") == nil)
            #expect(limiter.admit(bucket: nil) == nil)
            #expect(limiter.admit(bucket: nil) != nil)
            clock.advance(61)
            #expect(limiter.admit(bucket: "print") == nil)
            #expect(limiter.admit(bucket: "print") == nil)
            #expect(limiter.admit(bucket: "print") != nil)
        }

        @Test func rateLimiterReportsTheWait() {
            let clock = ClockBox()
            let limiter = RateLimiter(limits: APILimits(maxBodyBytes: 1, requestsPerMinute: 1), clock: { clock.now })
            #expect(limiter.admit() == nil)
            clock.advance(10)
            #expect(limiter.admit() == 51)
        }

        @Test func tokenStoreIsPrivateAndStable() throws {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("fermium-token-\(UUID().uuidString)", isDirectory: true)
            defer { try? FileManager.default.removeItem(at: folder) }
            let store = TokenStore(url: folder.appendingPathComponent("token"))
            let first = store.load()
            #expect(first.count == 64)
            #expect(store.load() == first)
            let mode = try FileManager.default.attributesOfItem(atPath: store.url.path)[.posixPermissions] as? Int
            #expect(mode == 0o600)
            let second = store.rotate()
            #expect(second != first)
            #expect(store.load() == second)
            #expect(try FileManager.default.attributesOfItem(atPath: store.url.path)[.posixPermissions] as? Int == 0o600)
            #expect(TokenStore.constantTimeEqual("abc", "abc"))
            #expect(!TokenStore.constantTimeEqual("abc", "abd"))
            #expect(!TokenStore.constantTimeEqual("abc", "ab"))
            #expect(!TokenStore.constantTimeEqual("", ""))
        }

        @Test func originRules() {
            let guardrail = RequestGuard(identity: SampleAPI.identity)
            #expect(guardrail.checkOrigin(nil, policy: .refuseAny, method: "GET", path: "/") == nil)
            #expect(guardrail.checkOrigin("http://127.0.0.1:1", policy: .refuseAny, method: "GET", path: "/")?.status == 403)
            #expect(guardrail.checkOrigin("http://127.0.0.1:1", policy: .allowLoopback, method: "GET", path: "/") == nil)
            #expect(guardrail.checkOrigin("http://localhost", policy: .allowLoopback, method: "GET", path: "/") == nil)
            #expect(guardrail.checkOrigin("http://[::1]:5", policy: .allowLoopback, method: "GET", path: "/") == nil)
            #expect(guardrail.checkOrigin("http://evil.example", policy: .allowLoopback, method: "GET", path: "/")?.errorCode == "origin_not_allowed")
            #expect(RequestGuard.isLoopback("127.0.0.1"))
            #expect(RequestGuard.isLoopback("::ffff:127.0.0.1"))
            #expect(!RequestGuard.isLoopback("10.0.0.1"))
            #expect(!RequestGuard.isLoopback(nil))
        }

        @Test func contractMatchesTheSampleRoutes() {
            let routes = SampleAPI.description.endpoints.map { (method: $0.verb.rawValue, path: $0.path) }
            #expect(APIContract.assertDocumented(routes: routes, description: SampleAPI.description).isEmpty)
        }
    }
}

final class ClockBox: @unchecked Sendable {
    private let lock = NSLock()
    private var instant = ContinuousClock.now

    var now: ContinuousClock.Instant { lock.withLock { instant } }

    func advance(_ seconds: Int) {
        lock.withLock { instant = instant.advanced(by: .seconds(seconds)) }
    }
}
