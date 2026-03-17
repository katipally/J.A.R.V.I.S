import Foundation

/// Shared configuration for backend services.
enum BackendConfig {
    static let baseURL = URL(string: "http://127.0.0.1:8008")!

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            let str = try container.decode(String.self)

            // Try ISO8601 with fractional seconds + timezone (e.g. 2026-03-06T00:32:43.237Z)
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = iso.date(from: str) { return date }

            // Try ISO8601 without fractional seconds (e.g. 2026-03-06T00:32:43Z)
            iso.formatOptions = [.withInternetDateTime]
            if let date = iso.date(from: str) { return date }

            // Try without timezone — backend sends naive datetimes like "2026-03-06T00:32:43.237935"
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.timeZone = TimeZone(identifier: "UTC")
            // With fractional seconds
            df.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSSSS"
            if let date = df.date(from: str) { return date }
            df.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSS"
            if let date = df.date(from: str) { return date }
            // Without fractional seconds
            df.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
            if let date = df.date(from: str) { return date }

            // Space-separated formats (SQLite default: "2026-03-06 00:32:43.237935")
            df.dateFormat = "yyyy-MM-dd HH:mm:ss.SSSSSS"
            if let date = df.date(from: str) { return date }
            df.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
            if let date = df.date(from: str) { return date }
            df.dateFormat = "yyyy-MM-dd HH:mm:ss"
            if let date = df.date(from: str) { return date }

            // Space-separated with timezone offset (e.g. "2026-03-06 00:32:43.237935+00:00")
            df.dateFormat = "yyyy-MM-dd HH:mm:ss.SSSSSSxx"
            if let date = df.date(from: str) { return date }
            df.dateFormat = "yyyy-MM-dd HH:mm:ssxx"
            if let date = df.date(from: str) { return date }

            // Date only
            df.dateFormat = "yyyy-MM-dd"
            if let date = df.date(from: str) { return date }

            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Cannot parse date: \(str)")
        }
        return d
    }()

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()
}

/// Backend HTTP errors with structured information.
enum BackendError: LocalizedError {
    case httpError(statusCode: Int, body: String)
    case noData
    case invalidURL(String)

    var errorDescription: String? {
        switch self {
        case .httpError(let code, let body):
            return "HTTP \(code): \(body)"
        case .noData:
            return "No data received from server"
        case .invalidURL(let path):
            return "Invalid URL path: \(path)"
        }
    }
}

/// Lightweight timing helper used to detect potentially hitchy UI work.
enum ResponsivenessProfiler {
    struct Scope {
        private let label: String
        private let thresholdMS: Double
        private let startTime: CFAbsoluteTime
        private let threadLabel: String

        fileprivate init(label: String, thresholdMS: Double) {
            self.label = label
            self.thresholdMS = thresholdMS
            self.startTime = CFAbsoluteTimeGetCurrent()
            self.threadLabel = Thread.isMainThread ? "main-thread" : "background"
        }

        func end(file: StaticString = #fileID, line: UInt = #line) {
#if DEBUG
            let elapsedMS = (CFAbsoluteTimeGetCurrent() - startTime) * 1000
            guard elapsedMS >= thresholdMS else { return }
            print("[Perf] \(label) took \(String(format: "%.1f", elapsedMS))ms on \(threadLabel) (\(file):\(line))")
#endif
        }
    }

    @MainActor
    static func beginMain(_ label: String, thresholdMS: Double = 16.0) -> Scope {
        Scope(label: label, thresholdMS: thresholdMS)
    }

    static func begin(_ label: String, thresholdMS: Double = 50.0) -> Scope {
        Scope(label: label, thresholdMS: thresholdMS)
    }

    @MainActor
    static func cooperativeYield() async {
        await Task.yield()
    }
}
