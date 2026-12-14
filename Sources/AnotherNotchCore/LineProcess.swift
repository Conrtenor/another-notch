import Foundation

/// Thread-safe counter (used to prove the reader doesn't spin).
final class ReadCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var n = 0
    func increment() { lock.lock(); n += 1; lock.unlock() }
    func load() -> Int { lock.lock(); defer { lock.unlock() }; return n }
}

/// Runs a child process and delivers its stdout line by line on the main thread.
/// `onExit` fires once, after the last line, when the process has exited and its output is drained.
@MainActor
public final class LineProcess {
    public var onLine: ((Data) -> Void)?
    public var onExit: ((Int32) -> Void)?
    let reads = ReadCounter()

    private let process = Process()
    private var splitter = LineSplitter()
    private var reachedEOF = false
    private var exitCode: Int32?

    public init(executable: URL, arguments: [String], environment: [String: String]? = nil) {
        process.executableURL = executable
        process.arguments = arguments
        if let environment { process.environment = environment }
    }

    public var isRunning: Bool { process.isRunning }

    public func run() throws {
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        let reads = self.reads
        // Main-queue hops keep data, end-of-file and exit in order.
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            reads.increment()
            let data = handle.availableData
            if data.isEmpty {
                // End of file: stop reading, or this handler fires in a tight loop.
                handle.readabilityHandler = nil
                DispatchQueue.main.async { MainActor.assumeIsolated { self?.endOfFile() } }
                return
            }
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.consume(data) } }
        }
        process.terminationHandler = { [weak self] p in
            let code = p.terminationStatus
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.exited(code) } }
        }
        try process.run()
    }

    /// Stops the process without reporting its exit.
    public func terminate() {
        onLine = nil
        onExit = nil
        if process.isRunning { process.terminate() }
    }

    private func consume(_ data: Data) {
        for line in splitter.append(data) { onLine?(line) }
    }

    private func endOfFile() {
        reachedEOF = true
        finishIfDone()
    }

    private func exited(_ code: Int32) {
        exitCode = code
        finishIfDone()
    }

    private func finishIfDone() {
        guard reachedEOF, let exitCode else { return }
        if let last = splitter.remainder() { onLine?(last) }
        let handler = onExit
        onExit = nil
        handler?(exitCode)
    }
}

/// Splits a byte stream into lines. Each chunk is searched once with memchr, so a long line
/// arriving in many chunks costs no more than its length (artwork lines are ~150 KB).
struct LineSplitter {
    private var pending = Data()

    mutating func append(_ chunk: Data) -> [Data] {
        var lines: [Data] = []
        var start = 0
        chunk.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            guard let base = raw.baseAddress else { return }
            while start < raw.count, let hit = memchr(base + start, 0x0A, raw.count - start) {
                let end = base.distance(to: UnsafeRawPointer(hit))
                var line = pending
                line.append(Data(bytes: base + start, count: end - start))
                pending = Data()
                lines.append(line)
                start = end + 1
            }
            if start < raw.count { pending.append(Data(bytes: base + start, count: raw.count - start)) }
        }
        return lines
    }

    /// What's left after the last newline, once; nil if nothing.
    mutating func remainder() -> Data? {
        defer { pending = Data() }
        return pending.isEmpty ? nil : pending
    }
}
