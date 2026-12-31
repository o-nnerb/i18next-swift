// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

internal import SwiftAsyncStream

/// Loads bundles from a ``Backend`` into the ``ResourceStore``.
///
/// - Concurrent requests for the same bundle share one read.
/// - Bundles already in the store are not read again.
/// - A bundle whose read failed is not retried by later loads (so `pt-BR` isn't requested on every language
///   switch when only `pt` exists). `force` clears that.
/// - A missing key is created once. It is only sent again if creating it failed.
final class BackendConnector: Sendable {
    enum Outcome: Sendable {
        case available
        case loaded(ResourceKey)
        case failed(LoadFailure)
    }

    private struct State {
        var inflight: [ResourceKey: Task<Outcome, Never>] = [:]
        var failed: Set<ResourceKey> = []
        /// The creations that are running, waiting or done.
        var created: Set<Creation> = []
    }

    private struct Creation: Hashable {
        let languages: [String]
        let namespace: String
        let key: String
        let fallbackValue: String?
        let isUpdate: Bool
    }

    /// How many creations are remembered before starting over, so that generated keys can't pile up.
    private static let maximumRemembered = 10_000

    private let backend: any Backend
    private let store: ResourceStore
    private let options: BackendOptions
    private let readSlots: AsyncSemaphore
    private let createSlots: AsyncSemaphore
    private let state = Protected(State())

    init(backend: any Backend, store: ResourceStore, options: BackendOptions) {
        self.backend = backend
        self.store = store
        self.options = options
        self.readSlots = AsyncSemaphore(permits: max(1, options.maxParallelReads))
        self.createSlots = AsyncSemaphore(permits: max(1, options.maxParallelCreates))
    }

    /// Every caller that asked for a bundle is told how it went (`onEvent`), also when another caller's read served it.
    func load(
        languages: [String],
        namespaces: [String],
        force: Bool = false,
        onEvent: @Sendable (I18nextEvent) -> Void
    ) async -> LoadReport {
        var seen: Set<ResourceKey> = []
        var keys: [ResourceKey] = []
        for language in languages {
            for namespace in namespaces {
                let key = ResourceKey(language: language, namespace: namespace)
                if seen.insert(key).inserted { keys.append(key) }
            }
        }

        let outcomes = await withTaskGroup(of: Outcome.self) { group in
            for key in keys {
                group.addTask { await self.ensureLoaded(key, force: force) }
            }
            var all: [Outcome] = []
            for await outcome in group { all.append(outcome) }
            return all
        }

        var report = LoadReport()
        for outcome in outcomes {
            switch outcome {
            case .available: break
            case .loaded(let key): report.loaded.append(key)
            case .failed(let failure): report.failures.append(failure)
            }
        }
        for key in report.loaded { onEvent(.loaded(key)) }
        for failure in report.failures { onEvent(.failedLoading(failure)) }
        report.loaded.sort { $0.description < $1.description }
        report.failures.sort { $0.key.description < $1.key.description }
        return report
    }

    /// A load for `key` has finished, successfully or not, and none is running.
    func isSettled(_ key: ResourceKey) -> Bool {
        let (running, failed) = state.withLock { ($0.inflight[key] != nil, $0.failed.contains(key)) }
        return !running && (failed || store.hasResourceBundle(lng: key.language, ns: key.namespace))
    }

    /// Asks the backend to create a key `t` could not find. Fire and forget, as in i18next.
    func create(_ missing: MissingKey) {
        let creation = Creation(
            languages: missing.languages,
            namespace: missing.namespace,
            key: missing.key,
            fallbackValue: missing.fallbackValue,
            isUpdate: missing.isUpdate
        )
        let isNew = state.withLock { state in
            if state.created.count >= Self.maximumRemembered { state.created.removeAll() }
            return state.created.insert(creation).inserted
        }
        guard isNew else { return }

        let backend = backend
        Task {
            do {
                try await createSlots.withPermit {
                    let language = creation.languages.first ?? ""
                    try await self.withDeadline(language: language, namespace: creation.namespace) {
                        try await backend.create(
                            languages: creation.languages,
                            namespace: creation.namespace,
                            key: creation.key,
                            fallbackValue: creation.fallbackValue,
                            isUpdate: creation.isUpdate
                        )
                    }
                }
            } catch {
                state.withLock { _ = $0.created.remove(creation) }
            }
        }
    }

    private func ensureLoaded(_ key: ResourceKey, force: Bool) async -> Outcome {
        if !force {
            if store.hasResourceBundle(lng: key.language, ns: key.namespace) { return .available }
            if state.withLock({ $0.failed.contains(key) }) { return .available }
        }

        let task = state.withLock { state -> Task<Outcome, Never> in
            if let running = state.inflight[key] { return running }
            let task = Task { await self.readAndStore(key, force: force) }
            state.inflight[key] = task
            return task
        }
        return await task.value
    }

    /// Runs as its own task, so cancelling one waiter never cancels a read other callers share.
    private func readAndStore(_ key: ResourceKey, force: Bool) async -> Outcome {
        let outcome = await readWithRetry(key, force: force)
        state.withLock { state in
            state.inflight[key] = nil
            if case .failed = outcome { state.failed.insert(key) } else { state.failed.remove(key) }
        }
        return outcome
    }

    private func read(_ key: ResourceKey) async throws -> JSONValue {
        let backend = backend
        return try await withDeadline(language: key.language, namespace: key.namespace) {
            try await backend.read(language: key.language, namespace: key.namespace)
        }
    }

    /// `operation` within ``BackendOptions/readTimeoutMilliseconds``. A task group would wait for a backend that
    /// ignores cancellation, so the call is left behind instead, and what it returns later is dropped.
    private func withDeadline<Value: Sendable>(
        language: String,
        namespace: String,
        _ operation: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        let limit = options.readTimeoutMilliseconds
        guard limit > 0 else { return try await operation() }

        let (nanoseconds, overflow) = UInt64(limit).multipliedReportingOverflow(by: 1_000_000)
        let waiting = Protected<CheckedContinuation<Value, any Error>?>(nil)

        return try await withCheckedThrowingContinuation { continuation in
            waiting.withLock { $0 = continuation }

            // True for the one that answers first.
            @Sendable func finish(_ result: Result<Value, any Error>) -> Bool {
                let continuation = waiting.withLock { waiting in
                    defer { waiting = nil }
                    return waiting
                }
                continuation?.resume(with: result)
                return continuation != nil
            }

            let running = Task { try await operation() }
            let deadline = Task {
                try await Task.sleep(nanoseconds: overflow ? .max : nanoseconds)
                if finish(.failure(BackendTimeoutError(language: language, namespace: namespace))) {
                    running.cancel()
                }
            }
            Task {
                _ = finish(await running.result)
                deadline.cancel()
            }
        }
    }

    private func readWithRetry(_ key: ResourceKey, force: Bool) async -> Outcome {
        var delay = UInt64(max(0, options.retryDelayMilliseconds))
        var attempt = 0

        while true {
            do {
                let bundle = try await readSlots.withPermit {
                    try await self.read(key)
                }
                if force {
                    store.setResourceBundle(lng: key.language, ns: key.namespace, resources: bundle)
                } else {
                    store.addResourceBundle(lng: key.language, ns: key.namespace, resources: bundle)
                }
                return .loaded(key)
            } catch {
                guard error is any RetryableBackendError, attempt < options.maxRetries else {
                    return .failed(LoadFailure(key: key, error: error))
                }
                attempt += 1
                try? await Task.sleep(nanoseconds: delay * 1_000_000)
                delay *= 2
            }
        }
    }
}
