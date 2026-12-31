// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

import I18next
import Testing

@testable import I18nextHTTP

private func ok(_ body: String) -> TestServer.Response { .init(status: 200, body: body) }

private func makeI18n(
    server: TestServer,
    lng: String = "pt",
    loadPath: String = "locales/{{lng}}/{{ns}}.json",
    headers: [String: String] = [:],
    configure: (inout I18next.Options) -> Void = { _ in }
) throws -> I18next {
    let backend = try HTTPBackend(baseURL: server.baseURL, loadPath: loadPath, headers: headers, timeoutSeconds: 5)
    return I18next { options in
        options.lng = lng
        options.fallbackLng = .none
        options.backend = backend
        options.backendOptions.retryDelayMilliseconds = 1
        configure(&options)
    }
}

@Suite("HTTPBackend read", .serialized)
struct HTTPBackendTests {
    @Test func loadsBundlesAndTranslates() async throws {
        let server = try TestServer { request, _ in
            switch request.path {
            case "/locales/pt/translation.json": ok(#"{"hello":"Olá","nested":{"a":"b"}}"#)
            case "/locales/pt/common.json": ok(#"{"ok":"Certo"}"#)
            default: .init(status: 404, body: "{}")
            }
        }
        defer { server.stop() }

        let i18n = try makeI18n(server: server) { $0.ns = ["translation", "common"] }
        let report = await i18n.initialize()

        #expect(report.isComplete)
        #expect(i18n.t("hello") == "Olá")
        #expect(i18n.t("nested.a") == "b")
        #expect(i18n.t("common:ok") == "Certo")
    }

    @Test func aBodyThatNeverEndsHasADeadline() async throws {
        let server = try TestServer { _, _ in .init(trickles: true) }
        defer { server.stop() }

        let backend = try HTTPBackend(baseURL: server.baseURL, timeoutSeconds: 3, resourceTimeoutSeconds: 1)
        let error = await #expect(throws: HTTPTransientError.self) {
            try await backend.read(language: "pt", namespace: "translation")
        }

        // The server would have gone on for five seconds, and no gap between bytes reaches `timeoutSeconds`.
        #expect(error?.underlying.map { "\(type(of: $0))" } == "ResourceTimeoutError", "\(server.summary)")
    }

    @Test func sendsAcceptAndCustomHeaders() async throws {
        let server = try TestServer { _, _ in ok(#"{"k":"v"}"#) }
        defer { server.stop() }

        let i18n = try makeI18n(server: server, headers: ["X-Api-Key": "secret"])
        await i18n.initialize()

        let request = try #require(server.requests.first)
        #expect(request.headers["x-api-key"] == "secret")
        #expect(request.headers["accept"]?.contains("application/json") == true)
        #expect(i18n.t("k") == "v")
    }

    @Test func aRedirectToAnotherOriginDoesNotTakeTheCustomHeaders() async throws {
        let elsewhere = try TestServer { _, _ in ok(#"{"k":"v"}"#) }
        defer { elsewhere.stop() }
        let target = "\(elsewhere.baseURL)/moved.json"
        let server = try TestServer { _, _ in .init(status: 302, location: target) }
        defer { server.stop() }

        let backend = try HTTPBackend(baseURL: server.baseURL, headers: ["X-Api-Key": "secret"], timeoutSeconds: 5)
        let bundle = try await backend.read(language: "pt", namespace: "translation")

        #expect(bundle == ["k": "v"])
        #expect(server.requests.first?.headers["x-api-key"] == "secret")
        let moved = try #require(elsewhere.requests.first, "\(server.summary)")
        #expect(moved.headers["x-api-key"] == nil)
        #expect(moved.headers["accept"]?.contains("application/json") == true)
    }

    @Test func aRedirectOnTheSameOriginKeepsTheCustomHeaders() async throws {
        let server = try TestServer { request, _ in
            request.path == "/moved.json" ? ok(#"{"k":"v"}"#) : .init(status: 302, location: "/moved.json")
        }
        defer { server.stop() }

        let backend = try HTTPBackend(baseURL: server.baseURL, headers: ["X-Api-Key": "secret"], timeoutSeconds: 5)
        _ = try await backend.read(language: "pt", namespace: "translation")

        #expect(server.requests.map(\.path) == ["/locales/pt/translation.json", "/moved.json"])
        #expect(server.requests.last?.headers["x-api-key"] == "secret")
    }

    @Test func languageAndNamespaceStayInsideTheirSegment() async throws {
        let server = try TestServer { _, _ in ok("{}") }
        defer { server.stop() }

        let backend = try HTTPBackend(
            baseURL: server.baseURL,
            loadPath: "locales/{{lng}}/{{ns}}.json?lng={{lng}}",
            timeoutSeconds: 5
        )
        _ = try await backend.read(language: "x?admin=1", namespace: "a#b")
        _ = try await backend.read(language: "%2e%2e%2f", namespace: "é b")
        _ = try await backend.read(language: "sr@latin", namespace: "a:b")

        #expect(
            server.requests.map(\.target) == [
                "/locales/x%3Fadmin=1/a%23b.json?lng=x?admin%3D1",
                "/locales/%252e%252e%252f/%C3%A9%20b.json?lng=%252e%252e%252f",
                "/locales/sr@latin/a:b.json?lng=sr%40latin",
            ]
        )
    }

    @Test(arguments: [false, true])
    func aBundleLargerThanTheLimitIsRefused(omitsLength: Bool) async throws {
        let body = #"{"k":"0123456789"}"#
        let server = try TestServer { _, _ in .init(body: body, omitsLength: omitsLength) }
        defer { server.stop() }

        func read(limit: Int) async throws -> JSONValue {
            let backend = try HTTPBackend(baseURL: server.baseURL, timeoutSeconds: 5, maximumResponseBytes: limit)
            return try await backend.read(language: "pt", namespace: "translation")
        }

        #expect(try await read(limit: body.utf8.count) == ["k": "0123456789"])
        await #expect(throws: HTTPResponseTooLargeError(maximumBytes: body.utf8.count - 1), "\(server.summary)") {
            try await read(limit: body.utf8.count - 1)
        }
    }

    @Test func theBodyOfAFailureIsNotHeldToTheLimit() async throws {
        let server = try TestServer { _, _ in .init(status: 404, body: String(repeating: "x", count: 1000)) }
        defer { server.stop() }

        let backend = try HTTPBackend(baseURL: server.baseURL, timeoutSeconds: 5, maximumResponseBytes: 10)
        await #expect(throws: BackendError.notFound(language: "pt", namespace: "translation")) {
            try await backend.read(language: "pt", namespace: "translation")
        }
    }

    @Test func notFoundIsFinalAndNotRetried() async throws {
        let server = try TestServer { _, _ in .init(status: 404, body: "nope") }
        defer { server.stop() }

        let report = await (try makeI18n(server: server)).initialize()

        #expect(report.failures.count == 1)
        #expect(report.failures.first?.error as? BackendError == .notFound(language: "pt", namespace: "translation"))
        #expect(server.count(of: "/locales/pt/translation.json") == 1, "\(server.summary)")
    }

    @Test func serverErrorsAreRetriedUntilSuccess() async throws {
        let server = try TestServer { _, attempt in attempt < 3 ? .init(status: 503, body: "") : ok(#"{"hello":"Olá"}"#)
        }
        defer { server.stop() }

        let i18n = try makeI18n(server: server)
        let report = await i18n.initialize()

        #expect(report.isComplete)
        #expect(server.count(of: "/locales/pt/translation.json") == 3, "\(server.summary)")
        #expect(i18n.t("hello") == "Olá")
    }

    @Test func persistentServerErrorsExhaustRetries() async throws {
        let server = try TestServer { _, _ in .init(status: 500, body: "") }
        defer { server.stop() }

        let i18n = try makeI18n(server: server) { $0.backendOptions.maxRetries = 2 }
        let report = await i18n.initialize()

        let failure = try #require(report.failures.first)
        #expect((failure.error as? HTTPTransientError)?.statusCode == 500)
        #expect(server.count(of: "/locales/pt/translation.json") == 3, "\(server.summary)")
    }

    @Test func otherStatusesAreFinal() async throws {
        let server = try TestServer { _, _ in .init(status: 403, body: "") }
        defer { server.stop() }

        let report = await (try makeI18n(server: server)).initialize()

        guard case .unexpectedStatus(403)? = report.failures.first?.error as? HTTPBackendError else {
            Issue.record("expected unexpectedStatus(403), got \(String(describing: report.failures.first?.error))")
            return
        }
        #expect(server.count(of: "/locales/pt/translation.json") == 1, "\(server.summary)")
    }

    @Test func invalidJSONIsFinal() async throws {
        let server = try TestServer { _, _ in ok("<html>not json</html>") }
        defer { server.stop() }

        let report = await (try makeI18n(server: server)).initialize()

        guard case .invalidResponse? = report.failures.first?.error as? HTTPBackendError else {
            Issue.record("expected invalidResponse, got \(String(describing: report.failures.first?.error))")
            return
        }
        #expect(server.count(of: "/locales/pt/translation.json") == 1, "\(server.summary)")
    }

    /// What `read` throws when the server answers `status`. The status travels in the namespace (`s408`), so the
    /// answer is the same whichever test server receives the request.
    private func readOutcome(for status: Int) async throws -> (thrown: String, summary: String) {
        let server = try TestServer { request, _ in
            let code = request.path.split(separator: "/").last.flatMap { Int($0.dropFirst()) } ?? 500
            return .init(status: code, body: code == 200 ? #"{"k":"v"}"# : "")
        }
        defer { server.stop() }
        let backend = try HTTPBackend(baseURL: server.baseURL, loadPath: "{{ns}}", timeoutSeconds: 5)
        do {
            let value = try await backend.read(language: "pt", namespace: "s\(status)")
            return ("value \(value == ["k": "v"])", server.summary)
        } catch let error as HTTPTransientError {
            return ("transient \(error.statusCode.map(String.init) ?? "nil")", server.summary)
        } catch BackendError.notFound {
            return ("notFound", server.summary)
        } catch HTTPBackendError.unexpectedStatus(let code) {
            return ("unexpected \(code)", server.summary)
        } catch {
            return ("other \(error)", server.summary)
        }
    }

    @Test(arguments: [
        (200, "value true"), (204, "other invalidResponse"), (404, "notFound"), (410, "notFound"),
        (408, "transient 408"), (425, "transient 425"), (429, "transient 429"), (500, "transient 500"),
        (503, "transient 503"), (400, "unexpected 400"), (401, "unexpected 401"), (403, "unexpected 403"),
        (301, "unexpected 301"),
    ])
    func readStatusesAreMapped(status: Int, expected: String) async throws {
        let result = try await readOutcome(for: status)
        #expect(result.thrown.hasPrefix(expected), "status \(status): \(result.thrown), \(result.summary)")
    }

    @Test func connectionFailureIsTransient() async throws {
        let server = try TestServer { _, _ in ok("{}") }
        let url = server.baseURL
        server.stop()  // nothing listens on that port any more

        let backend = try HTTPBackend(baseURL: url, timeoutSeconds: 2)
        await #expect(throws: HTTPTransientError.self) {
            try await backend.read(language: "pt", namespace: "translation")
        }
    }

    @Test func loadPathSupportsPrefixAndQuery() async throws {
        let server = try TestServer { _, _ in ok(#"{"k":"v"}"#) }
        defer { server.stop() }

        let backend = try HTTPBackend(
            baseURL: server.baseURL + "/cdn/",
            loadPath: "/i18n/{{ns}}.json?lng={{lng}}&v=3",
            timeoutSeconds: 5
        )
        _ = try await backend.read(language: "pt-BR", namespace: "common")

        let request = try #require(server.requests.first)
        #expect(request.path == "/cdn/i18n/common.json")
        #expect(request.target.contains("lng=pt-BR"))
        #expect(request.target.contains("v=3"))
    }

    @Test func rejectsUnsafeLanguageAndNamespace() async throws {
        let server = try TestServer { _, _ in ok("{}") }
        defer { server.stop() }
        let backend = try HTTPBackend(baseURL: server.baseURL)

        for (language, namespace) in [("../x", "t"), ("pt", "a/b"), ("", "t"), ("pt", "..")] {
            await #expect(throws: BackendError.self) {
                try await backend.read(language: language, namespace: namespace)
            }
        }
        #expect(server.requests.isEmpty)
    }
}

@Suite("HTTPBackend create", .serialized)
struct HTTPBackendCreateTests {
    private func waitForPost(_ server: TestServer) async {
        for _ in 0..<500 where !server.requests.contains(where: { $0.method == "POST" }) {
            try? await Task.sleep(nanoseconds: 10_000_000)
        }
    }

    @Test func saveMissingPostsTheKeyToAddPath() async throws {
        let server = try TestServer { request, _ in
            request.method == "GET" ? ok(#"{"hello":"Olá"}"#) : ok("{}")
        }
        defer { server.stop() }

        let i18n = try makeI18n(server: server, headers: ["X-Api-Key": "secret"]) { $0.saveMissing = true }
        await i18n.initialize()
        #expect(i18n.t("novo", .init(defaultValue: "Novo")) == "Novo")
        await waitForPost(server)

        let post = try #require(server.requests.first { $0.method == "POST" })
        #expect(post.path == "/locales/add/pt/translation")
        #expect(post.headers["content-type"]?.hasPrefix("application/json") == true)
        #expect(post.headers["x-api-key"] == "secret")
        #expect(try JSONValue(json: post.body) == ["novo": "Novo"])
    }

    @Test func sendsAnEmptyStringWithoutAFallbackAndKeepsTheKeyAsIs() async throws {
        let server = try TestServer { _, _ in ok("{}") }
        defer { server.stop() }
        let backend = try HTTPBackend(baseURL: server.baseURL)

        try await backend.create(
            languages: ["pt"],
            namespace: "common",
            key: "a.b c",
            fallbackValue: nil,
            isUpdate: false
        )

        let post = try #require(server.requests.first)
        #expect(post.method == "POST")
        #expect(post.path == "/locales/add/pt/common")
        #expect(try JSONValue(json: post.body) == ["a.b c": ""])
    }

    @Test func postsOncePerLanguageAndAttemptsAllBeforeFailing() async throws {
        let server = try TestServer { request, _ in
            request.path.contains("/pt/") ? .init(status: 503, body: "") : ok("{}")
        }
        defer { server.stop() }
        let backend = try HTTPBackend(baseURL: server.baseURL)

        await #expect(throws: HTTPTransientError.self) {
            try await backend.create(
                languages: ["pt", "en", "de"],
                namespace: "t",
                key: "k",
                fallbackValue: "v",
                isUpdate: false
            )
        }
        #expect(Set(server.requests.map(\.path)) == ["/locales/add/pt/t", "/locales/add/en/t", "/locales/add/de/t"])
    }

    @Test func customAddPathSupportsPrefixAndQuery() async throws {
        let server = try TestServer { _, _ in ok("{}") }
        defer { server.stop() }
        let backend = try HTTPBackend(
            baseURL: server.baseURL + "/app",
            addPath: "/save/{{ns}}?lng={{lng}}&v=1"
        )

        try await backend.create(languages: ["pt"], namespace: "common", key: "k", fallbackValue: "v", isUpdate: true)

        let post = try #require(server.requests.first)
        #expect(post.path == "/app/save/common")
        #expect(post.target.contains("lng=pt") && post.target.contains("v=1"))
    }

    @Test func aNilAddPathSendsNothing() async throws {
        let server = try TestServer { _, _ in ok("{}") }
        defer { server.stop() }
        let backend = try HTTPBackend(baseURL: server.baseURL, addPath: nil)

        try await backend.create(languages: ["pt"], namespace: "t", key: "k", fallbackValue: "v", isUpdate: false)

        #expect(server.requests.isEmpty)
    }

    /// What `create` throws when the server answers `status`. The status travels in the namespace (`s408`), so the
    /// answer is the same whichever test server receives the request.
    private func outcome(for status: Int) async throws -> (thrown: String, summary: String) {
        let server = try TestServer { request, _ in
            let code = request.path.split(separator: "/").last.flatMap { Int($0.dropFirst()) } ?? 500
            return .init(status: code, body: "")
        }
        defer { server.stop() }
        let backend = try HTTPBackend(baseURL: server.baseURL)
        do {
            try await backend.create(
                languages: ["pt"],
                namespace: "s\(status)",
                key: "k",
                fallbackValue: nil,
                isUpdate: false
            )
            return ("no error", server.summary)
        } catch let error as HTTPTransientError {
            return ("transient \(error.statusCode.map(String.init) ?? "nil")", server.summary)
        } catch HTTPBackendError.unexpectedStatus(let code) {
            return ("unexpected \(code)", server.summary)
        } catch {
            return ("other \(error)", server.summary)
        }
    }

    // One case at a time, and a limit per case. With all ten at once the Linux runner hung until the job timed out;
    // the limit turns a hang into a failure that names the status.
    @Test(
        .serialized,
        .timeLimit(.minutes(1)),
        arguments: [
            (408, "transient 408"), (425, "transient 425"), (429, "transient 429"), (500, "transient 500"),
            (503, "transient 503"), (400, "unexpected 400"), (403, "unexpected 403"), (301, "unexpected 301"),
            (200, "no error"), (204, "no error"),
        ]
    )
    func statusesAreMapped(status: Int, expected: String) async throws {
        let result = try await outcome(for: status)
        #expect(result.thrown == expected, "status \(status): \(result.thrown), \(result.summary)")
    }

    @Test func rejectsUnsafeLanguageAndNamespace() async throws {
        let server = try TestServer { _, _ in ok("{}") }
        defer { server.stop() }
        let backend = try HTTPBackend(baseURL: server.baseURL)

        for (languages, namespace) in [(["../x"], "t"), (["pt", "a/b"], "t"), (["pt"], "..")] {
            await #expect(throws: BackendError.self) {
                try await backend.create(
                    languages: languages,
                    namespace: namespace,
                    key: "k",
                    fallbackValue: nil,
                    isUpdate: false
                )
            }
        }
        #expect(server.requests.isEmpty)
    }
}
@Suite("HTTPBackend configuration")
struct HTTPBackendConfigurationTests {
    @Test func validatesBaseURL() {
        for bad in [
            "", "example.com", "ftp://example.com", "https://", "https://example.com?x=1", "https://example.com#f",
            "//example.com",
        ] {
            #expect(throws: HTTPBackendError.self, "\(bad)") { try HTTPBackend(baseURL: bad) }
        }
        #expect(throws: HTTPBackendError.self) { try HTTPBackend(baseURL: "https://example.com", timeoutSeconds: 0) }
        #expect((try? HTTPBackend(baseURL: "https://example.com:8443/app/")) != nil)
        #expect((try? HTTPBackend(baseURL: "http://localhost:3000")) != nil)
    }

    @Test func addPathDefaultsToI18nextHTTPBackends() throws {
        let backend = try HTTPBackend(baseURL: "https://example.com")
        #expect(backend.addPath == "locales/add/{{lng}}/{{ns}}")
        #expect(backend.expandedAddPath(language: "pt", namespace: "common").path == "locales/add/pt/common")
    }

    @Test func expandsLoadPath() throws {
        let backend = try HTTPBackend(
            baseURL: "https://example.com",
            loadPath: "/l/{{lng}}/{{ns}}.json?lng={{lng}}&x=1&flag"
        )
        let expanded = backend.expandedLoadPath(language: "pt", namespace: "common")
        #expect(expanded.path == "l/pt/common.json")
        #expect(expanded.query.map { "\($0.0)=\($0.1)" } == ["lng=pt", "x=1", "flag="])
    }
}
