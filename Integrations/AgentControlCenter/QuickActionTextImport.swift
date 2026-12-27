import AppKit
import UniformTypeIdentifiers
import os

/// A single local read. The panel can abandon the result immediately. Keep
/// the read slot until the I/O actually returns, even after a UI timeout.
@MainActor
final class QuickActionTextImport {
    typealias Outcome = Result<QuickTextSource, QuickTextSource.Failure>
    private static let slot = DispatchSemaphore(value: 1)
    private let cancelled = OSAllocatedUnfairLock(initialState: false)
    private var completion: ((Outcome) -> Void)?
    private var timer: Task<Void, Never>?
    private var started = false
    private var imageStart: ContinuousClock.Instant?

    var imageElapsed: Int? {
        imageStart.map { max(0, Int($0.duration(to: .now).components.seconds)) }
    }

    static func isImage(_ url: URL) -> Bool { url.pathExtension.lowercased() == "png" }

    static func makePicker() -> NSOpenPanel {
        let picker = NSOpenPanel()
        picker.allowedContentTypes = QuickTextSource.extensions.compactMap { UTType(filenameExtension: $0) } + [.png]
        picker.allowsOtherFileTypes = false
        picker.canChooseFiles = true
        picker.canChooseDirectories = false
        picker.canCreateDirectories = false
        picker.allowsMultipleSelection = false
        picker.resolvesAliases = false
        picker.canDownloadUbiquitousContents = false
        picker.canResolveUbiquitousConflicts = false
        picker.message = L10n.t("codex.sourcePicker")
        return picker
    }

    func start(_ url: URL, timeout: Duration = .seconds(5), completion: @escaping (Outcome) -> Void) {
        guard !started, !cancelled.withLock({ $0 }) else { completion(.failure(.stopped)); return }
        started = true
        let slot = Self.slot
        guard slot.wait(timeout: .now()) == .success else { completion(.failure(.busy)); return }
        self.completion = completion
        let start = ContinuousClock.now
        let deadline = start + timeout
        let isPNG = Self.isImage(url)
        if isPNG { imageStart = start }
        let cancelled = self.cancelled
        timer = Task { @MainActor [weak self] in
            do { try await Task.sleep(until: deadline, clock: .continuous) } catch { return }
            self?.finish(.failure(.timeout))
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result: Outcome
            do {
                let stopped: @Sendable () -> Bool = {
                    cancelled.withLock { $0 } || ContinuousClock.now >= deadline
                }
                let source = try autoreleasepool {
                    if isPNG {
                        return try QuickImageSource.read(url, deadline: deadline, cancelled: stopped)
                    }
                    return try QuickTextSource.read(url, cancelled: stopped)
                }
                result = .success(source)
            } catch let error as QuickTextSource.Failure {
                result = .failure(error)
            } catch {
                result = .failure(.unavailable)
            }
            slot.signal()
            DispatchQueue.main.async { [weak self] in
                self?.finish(ContinuousClock.now >= deadline ? .failure(.timeout) : result)
            }
        }
    }

    func cancel() {
        cancelled.withLock { $0 = true }
        imageStart = nil
        timer?.cancel()
        timer = nil
        completion = nil
    }

    private func finish(_ result: Outcome) {
        guard let completion else { return }
        cancel()
        completion(result)
    }
}
