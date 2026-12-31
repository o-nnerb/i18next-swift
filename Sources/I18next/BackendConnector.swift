// Copyright (c) 2026 Brenno Giovanini de Moura
// SPDX-License-Identifier: MIT

internal import SwiftAsyncStream

/// Loads bundles from a ``Backend`` into the ``ResourceStore``.
///
/// - Concurrent requests for the same bundle share one read.
/// - Bundles already in the store are not read again.
/// - A bundle whose read failed is not retried by later loads (so `pt-BR` isn't requested on every language
///   switch when only `pt` exists), which still report the failure. `force` reads it again.
/// - A forced load never takes what a read that had already started brings: it reads again once that one is done.
/// - A missing key is created once. It is only sent again if creating it failed.
final class BackendConnector: Sendable {
    enum Outcome: Sendable {
        case available
        case loaded(ResourceKey)
        case failed(LoadFailure)
        /// The caller was cancelled before the read ended.
        case abandoned
        /// An earlier read failed and nothing was read now.
        case stillFailed(LoadFailure)
    }

    private struct Read {
        let id: Int
        let force: Bool
        var hasStarted = false
        let task: Task<Outcome, Never>
    }

    private struct State {
        /// The latest read asked for each bundle.
        var inflight: [ResourceKey: Read] = [:]
        var reads = 0
        var failed: [ResourceKey: LoadFailure] = [:]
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
        onEvent: @escaping @Sendable (I18nextEvent) -> Void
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
                group.addTask { await self.ensureLoaded(key, force: force, onEvent: onEvent) }
            }
            var all: [Outcome] = []
            for await outcome in group { all.append(outcome) }
            return all
        }

        var report = LoadReport()
        var newFailures: [LoadFailure] = []
        for outcome in outcomes {
            switch outcome {
            case .available, .abandoned: break
            case .loaded(let key): report.loaded.append(key)
            case .failed(let failure):
                report.failures.append(failure)
                newFailures.append(failure)
            case .stillFailed(let failure): report.failures.append(failure)
            }
        }
        for key in report.loaded { onEvent(.loaded(key)) }
        for failure in newFailures { onEvent(.failedLoading(failure)) }
        report.loaded.sort { $0.description < $1.description }
        report.failures.sort { $0.key.description < $1.key.description }
        return report
    }

    /// A load for `key` has finished, successfully or not, and none is running.
    func isSettled(_ key: ResourceKey) -> Bool {
        let (running, failed) = state.withLock { ($0.inflight[key] != nil, $0.failed[key] != nil) }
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

    private func ensureLoaded(
        _ key: ResourceKey,
        force: Bool,
        onEvent: @escaping @Sendable (I18nextEvent) -> Void
    ) async -> Outcome {
        if !force {
            if store.hasResourceBundle(lng: key.language, ns: key.namespace) { return .available }
            if let failure = state.withLock({ $0.failed[key] }) { return .stillFailed(failure) }
        }

        let task = state.withLock { state -> Task<Outcome, Never> in
            let previous = state.inflight[key]
            // A forced load may only share a forced read that hasn't asked the backend yet.
            if let previous, !force || (previous.force && !previous.hasStarted) { return previous.task }
            state.reads += 1
            let id = state.reads
            let task = Task { await self.readAndStore(key, id: id, force: force, after: previous?.task) }
            state.inflight[key] = Read(id: id, force: force, task: task)
            return task
        }
        if let outcome = await Self.valueUnlessCancelled(of: task) { return outcome }
        // The caller leaves now, and is still told how the read went when it ends.
        Task {
            switch await task.value {
            case .loaded(let key): onEvent(.loaded(key))
            case .failed(let failure): onEvent(.failedLoading(failure))
            case .available, .abandoned, .stillFailed: break
            }
        }
        return .abandoned
    }

    /// What the read brings, or `nil` as soon as the caller is cancelled. The read goes on: others may share it.
    private static func valueUnlessCancelled(of task: Task<Outcome, Never>) async -> Outcome? {
        struct Waiting {
            var continuation: CheckedContinuation<Outcome?, Never>?
            var isCancelled = false
        }
        let waiting = Protected(Waiting())

        @Sendable func finish(_ outcome: Outcome?, cancelled: Bool) {
            let continuation = waiting.withLock { waiting in
                if cancelled { waiting.isCancelled = true }
                defer { waiting.continuation = nil }
                return waiting.continuation
            }
            continuation?.resume(returning: outcome)
        }

        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let isCancelled = waiting.withLock { waiting in
                    if !waiting.isCancelled { waiting.continuation = continuation }
                    return waiting.isCancelled
                }
                guard !isCancelled else { return continuation.resume(returning: nil) }
                Task { finish(await task.value, cancelled: false) }
            }
        } onCancel: {
            finish(nil, cancelled: true)
        }
    }

    /// Runs as its own task, so cancelling one waiter never cancels a read other callers share.
    private func readAndStore(
        _ key: ResourceKey,
        id: Int,
        force: Bool,
        after previous: Task<Outcome, Never>?
    ) async -> Outcome {
        // One at a time for each bundle, so that the older answer can't be stored over the newer.
        _ = await previous?.value
        let outcome = await readWithRetry(key, id: id, force: force)
        state.withLock { state in
            if state.inflight[key]?.id == id { state.inflight[key] = nil }
            if case .failed(let failure) = outcome { state.failed[key] = failure } else { state.failed[key] = nil }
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

    private func readWithRetry(_ key: ResourceKey, id: Int, force: Bool) async -> Outcome {
        var delay = UInt64(max(0, options.retryDelayMilliseconds))
        var attempt = 0

        while true {
            do {
                let bundle = try await readSlots.withPermit {
                    state.withLock { state in
                        if state.inflight[key]?.id == id { state.inflight[key]?.hasStarted = true }
                    }
                    return try await self.read(key)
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
