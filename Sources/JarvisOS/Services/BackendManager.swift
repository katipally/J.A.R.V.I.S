import Foundation

/// A single timestamped log entry from the backend.
struct LogEntry: Identifiable, Equatable {
    let id: UUID
    let timestamp: Date
    let text: String

    /// Detected log level parsed from the line content.
    var level: LogLevel {
        let upper = text.uppercased()
        if upper.contains("ERROR") || upper.contains("TRACEBACK") || upper.contains("EXCEPTION") {
            return .error
        } else if upper.contains("WARNING") || upper.contains("WARN") {
            return .warn
        } else if upper.contains("INFO") {
            return .info
        } else if upper.contains("DEBUG") {
            return .debug
        }
        return .info
    }

    enum LogLevel: String, CaseIterable, Identifiable {
        case all = "ALL"
        case error = "ERROR"
        case warn = "WARN"
        case info = "INFO"
        case debug = "DEBUG"

        var id: String { rawValue }
    }

    /// Formatted timestamp string for display.
    var formattedTimestamp: String {
        LogEntry.timestampFormatter.string(from: timestamp)
    }

    private static let timestampFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()
}

/// Manages the backend lifecycle via startup.sh for the Jarvis backend.
@MainActor
final class BackendManager: ObservableObject {
    enum Status: Equatable {
        case stopped
        case starting
        case running
        case error(String)
    }

    @Published private(set) var status: Status = .stopped
    @Published private(set) var resolvedPath: String = ""

    private var backendPath: String
    private var healthTask: Task<Void, Never>?
    private var pythonProcess: Process?
    private var restartCount = 0
    private static let maxRestartAttempts = 3

    /// Log file for backend stdout/stderr
    private var logFileHandle: FileHandle?
    private var logReadHandle: FileHandle?
    private var logTailTask: Task<Void, Never>?

    /// Live log entries from the backend (for Settings Logs tab)
    @Published var logEntries: [LogEntry] = []
    private static let maxLogLines = 1000

    /// `backendPath` is the directory containing startup.sh and the Python backend.
    init(backendPath: String? = nil) {
        if let backendPath {
            self.backendPath = backendPath
        } else {
            self.backendPath = Self.resolveBackendPath()
        }
        self.resolvedPath = self.backendPath
    }

    /// Try multiple strategies to locate the Backend/ directory.
    static func resolveBackendPath() -> String {
        let fm = FileManager.default
        let startupScript = "startup.sh"

        func hasStartup(_ dir: String) -> Bool {
            fm.fileExists(atPath: (dir as NSString).appendingPathComponent(startupScript))
        }

        // 0. Environment variable override (highest priority)
        if let envPath = ProcessInfo.processInfo.environment["JARVIS_BACKEND_PATH"] {
            if hasStartup(envPath) {
                print("[BackendManager] Path from JARVIS_BACKEND_PATH: \(envPath)")
                return envPath
            }
        }

        // 1. Info.plist embedded SRCROOT (Xcode builds — set by project.yml)
        if let srcRoot = Bundle.main.infoDictionary?["BackendSourceRoot"] as? String {
            if hasStartup(srcRoot) {
                print("[BackendManager] Path from Info.plist BackendSourceRoot: \(srcRoot)")
                return srcRoot
            }
        }

        // 2. Bundled resource (release builds — Backend/ inside .app)
        if let resourceURL = Bundle.main.resourceURL {
            let bundled = resourceURL.appendingPathComponent("Backend").path
            if hasStartup(bundled) {
                print("[BackendManager] Path from bundle resources: \(bundled)")
                return bundled
            }
        }

        // 3. CWD-relative project root Backend/ directory
        let cwdBackend = (fm.currentDirectoryPath as NSString).appendingPathComponent("Backend")
        if hasStartup(cwdBackend) {
            print("[BackendManager] Path from CWD: \(cwdBackend)")
            return cwdBackend
        }

        // 4. Alongside the executable (SPM .build/ layout)
        if let execDir = Bundle.main.executableURL?.deletingLastPathComponent() {
            let candidates = [
                execDir.appendingPathComponent("Backend").path,
                execDir.deletingLastPathComponent()
                    .deletingLastPathComponent()
                    .appendingPathComponent("Backend").path,
            ]
            for path in candidates where hasStartup(path) {
                print("[BackendManager] Path from executable relative: \(path)")
                return path
            }
        }

        // 5. Walk up from executable (DerivedData builds)
        if let execURL = Bundle.main.executableURL {
            var dir = execURL.deletingLastPathComponent()
            for _ in 0..<20 {
                let candidate = dir.appendingPathComponent("Backend").path
                if hasStartup(candidate) {
                    print("[BackendManager] Path from walk-up: \(candidate)")
                    return candidate
                }
                let parent = dir.deletingLastPathComponent()
                if parent == dir { break }
                dir = parent
            }
        }

        // 6. Common development locations
        let home = NSHomeDirectory()
        let devPaths = [
            "\(home)/Desktop/JOS/JarvisOS/Backend",
            "\(home)/Developer/JarvisOS/Backend",
            "\(home)/Projects/JarvisOS/Backend",
        ]
        for path in devPaths where hasStartup(path) {
            print("[BackendManager] Path from dev location: \(path)")
            return path
        }

        // 7. System-wide fallback
        print("[BackendManager] WARNING: Could not find Backend/ directory! Falling back to /usr/local/share/jarvis/Backend")
        return "/usr/local/share/jarvis/Backend"
    }

    // MARK: - Public

    func start() {
        switch status {
        case .starting:
            return
        case .running:
            restart()
            return
        default:
            break
        }

        status = .starting
        let scriptPath = (backendPath as NSString).appendingPathComponent("startup.sh")
        guard FileManager.default.fileExists(atPath: scriptPath) else {
            let msg = "startup.sh not found at: \(backendPath)\nSet JARVIS_BACKEND_PATH or check project.yml"
            print("[BackendManager] ERROR: \(msg)")
            status = .error(msg)
            return
        }

        Task {
            do {
                // Clean up any lingering process from a previous run
                await stopProcesses()
                try await waitForPortFree()
                try launchBackend()
                await pollHealth()
            } catch {
                status = .error(error.localizedDescription)
            }
        }
    }

    func restart() {
        healthTask?.cancel()
        status = .starting
        Task {
            await stopProcesses()
            // Small delay to let port free up
            try? await Task.sleep(for: .seconds(1))
            start()
        }
    }

    func stop() {
        healthTask?.cancel()
        healthTask = nil
        Task {
            await stopProcesses()
            status = .stopped
            restartCount = 0
        }
    }

    /// Allow updating the backend path from settings.
    func updateBackendPath(_ newPath: String) {
        backendPath = newPath
        resolvedPath = newPath
    }

    // MARK: - Private

    private func stopProcesses() async {
        logTailTask?.cancel()
        logTailTask = nil
        logReadHandle?.closeFile()
        logReadHandle = nil

        if let proc = pythonProcess, proc.isRunning {
            proc.terminate()
            proc.waitUntilExit()
        }
        pythonProcess = nil
        logFileHandle?.closeFile()
        logFileHandle = nil

        // Find and kill any process on port 8008
        let pids = await Self.findPIDsListening(on: 8008)
        if !pids.isEmpty {
            for pid in pids {
                kill(pid, SIGTERM)
            }
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    /// Wait for port 8008 to be free (max 5 seconds).
    private func waitForPortFree(maxAttempts: Int = 10) async throws {
        for _ in 0..<maxAttempts {
            let pids = await Self.findPIDsListening(on: 8008)
            if pids.isEmpty { return } // Port is free
            try await Task.sleep(for: .milliseconds(500))
        }
        print("[BackendManager] WARNING: Port 8008 still in use after waiting")
    }

    private nonisolated static func findPIDsListening(on port: Int) async -> [Int32] {
        await Task.detached(priority: .utility) {
            let profile = ResponsivenessProfiler.begin("startup.port-scan", thresholdMS: 40)
            defer { profile.end() }

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/sbin/lsof")
            process.arguments = ["-ti:\(port)"]
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = FileHandle.nullDevice
            do {
                try process.run()
                process.waitUntilExit()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                let output = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if output.isEmpty { return [] }
                return output
                    .components(separatedBy: .newlines)
                    .compactMap { Int32($0.trimmingCharacters(in: .whitespaces)) }
            } catch {
                return []
            }
        }.value
    }

    /// Launch startup.sh as a fire-and-forget process.
    /// Output is redirected to a log file to prevent pipe buffer deadlocks.
    private func launchBackend() throws {
        let proc = Process()
        let scriptPath = (backendPath as NSString).appendingPathComponent("startup.sh")

        proc.executableURL = URL(fileURLWithPath: "/bin/bash")
        proc.arguments = [scriptPath]
        proc.currentDirectoryURL = URL(fileURLWithPath: backendPath)

        // Ensure the script can find uv, python, and homebrew tools
        let home = ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory()
        let existingPath = ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin"
        proc.environment = ProcessInfo.processInfo.environment.merging([
            "PATH": "\(home)/.local/bin:\(home)/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:\(existingPath)",
            "HOME": home,
        ]) { _, new in new }

        // Redirect stdout/stderr to a log file to avoid pipe buffer deadlock.
        // startup.sh uses `exec uvicorn` so the process runs indefinitely —
        // if we used Pipe(), the buffer would fill and block the process.
        let logDir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("JarvisOS")
        try? FileManager.default.createDirectory(at: logDir, withIntermediateDirectories: true)
        let logURL = logDir.appendingPathComponent("backend.log")

        // Truncate and create the log file
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        let logHandle = try FileHandle(forWritingTo: logURL)
        logHandle.seekToEndOfFile()
        proc.standardOutput = logHandle
        proc.standardError = logHandle
        self.logFileHandle = logHandle

        // Termination handler: fires when backend process exits (crash or stop)
        proc.terminationHandler = { [weak self] p in
            print("[BackendManager] Backend exited with code \(p.terminationStatus)")
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.logFileHandle?.closeFile()
                self.logFileHandle = nil
                if case .running = self.status {
                    await self.autoRestart()
                } else if case .starting = self.status {
                    // Read last few lines of log for error message
                    let errorMsg = Self.readLastLines(from: logURL, count: 10)
                    self.status = .error(errorMsg.isEmpty ? "Backend startup failed (exit code \(p.terminationStatus))" : errorMsg)
                }
            }
        }

        try proc.run()
        self.pythonProcess = proc
        print("[BackendManager] Launched startup.sh (PID: \(proc.processIdentifier)), dir: \(backendPath)")
        startLogTailing(logURL: logURL)
    }

    /// Tail the backend log file and forward lines to logEntries + print().
    private func startLogTailing(logURL: URL) {
        logTailTask?.cancel()
        logReadHandle?.closeFile()

        guard let handle = try? FileHandle(forReadingFrom: logURL) else { return }
        handle.seekToEndOfFile()
        self.logReadHandle = handle

        logTailTask = Task { [weak self] in
            while !Task.isCancelled {
                let data = handle.availableData
                if data.isEmpty {
                    try? await Task.sleep(for: .milliseconds(250))
                    continue
                }
                guard let text = String(data: data, encoding: .utf8) else { continue }
                let newLines = text.components(separatedBy: .newlines).filter { !$0.isEmpty }
                let now = Date()
                let entries = newLines.map { LogEntry(id: UUID(), timestamp: now, text: $0) }
                for line in newLines {
                    print("[Backend] \(line)")
                }
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.logEntries.append(contentsOf: entries)
                    if self.logEntries.count > Self.maxLogLines {
                        self.logEntries.removeFirst(self.logEntries.count - Self.maxLogLines)
                    }
                }
            }
        }
    }

    /// Read the last N lines from a file (for error reporting).
    private static func readLastLines(from url: URL, count: Int) -> String {
        guard let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8) else { return "" }
        let lines = text.components(separatedBy: .newlines)
        return lines.suffix(count).joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func pollHealth(maxAttempts: Int = 90) async {
        healthTask?.cancel()
        healthTask = Task {
            // Wait for backend to boot (uv sync + uvicorn startup)
            try? await Task.sleep(for: .seconds(4))

            for attempt in 1...maxAttempts {
                if Task.isCancelled { return }

                // Check if process died during startup
                if let proc = pythonProcess, !proc.isRunning {
                    return
                }

                do {
                    let healthURL = BackendConfig.baseURL.appendingPathComponent("health")
                    let (_, resp) = try await URLSession.shared.data(from: healthURL)
                    if let http = resp as? HTTPURLResponse, http.statusCode == 200 {
                        print("[BackendManager] Backend healthy after \(attempt) attempt(s)")
                        status = .running
                        restartCount = 0
                        await heartbeat()
                        return
                    }
                } catch { /* retry */ }

                // Graduated backoff: first 5 → 2s, next 10 → 3s, rest → 5s
                let delay: Double
                if attempt <= 5 {
                    delay = 2
                } else if attempt <= 15 {
                    delay = 3
                } else {
                    delay = 5
                }
                try? await Task.sleep(for: .seconds(delay))
            }
            if case .starting = status {
                status = .error("Backend did not become healthy in time")
            }
        }
    }

    private func heartbeat() async {
        var consecutiveFailures = 0
        while !Task.isCancelled && status == .running {
            try? await Task.sleep(for: .seconds(30))
            if Task.isCancelled { return }
            do {
                let healthURL = BackendConfig.baseURL.appendingPathComponent("health")
                let (_, resp) = try await URLSession.shared.data(from: healthURL)
                if let http = resp as? HTTPURLResponse, http.statusCode == 200 {
                    consecutiveFailures = 0
                    continue
                }
                consecutiveFailures += 1
            } catch {
                consecutiveFailures += 1
            }
            if consecutiveFailures >= 3 && status == .running {
                await autoRestart()
                return
            }
        }
    }

    private func autoRestart() async {
        guard restartCount < Self.maxRestartAttempts else {
            status = .error("Backend crashed and max restart attempts (\(Self.maxRestartAttempts)) exceeded")
            return
        }
        restartCount += 1
        print("[BackendManager] Auto-restarting backend (attempt \(restartCount)/\(Self.maxRestartAttempts))...")
        status = .starting
        await stopProcesses()
        try? await Task.sleep(for: .seconds(1))
        do {
            try launchBackend()
            await pollHealth()
        } catch {
            status = .error("Auto-restart failed: \(error.localizedDescription)")
        }
    }
}
