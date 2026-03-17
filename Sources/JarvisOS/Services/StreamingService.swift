import Foundation

/// SSE event received from the backend streaming endpoint.
struct SSEStreamEvent: Sendable {
    let type: StreamEventType
    let data: StreamEventData

    /// Raw JSON string of the data payload (for debugging).
    let rawData: String
}

/// SSE client that streams agent execution events from the Jarvis backend.
/// Connects to GET /chat/events/{conversation_id} and yields typed events.
final class SSEService: @unchecked Sendable {

    static let shared = SSEService()

    private let baseURL: URL
    private let decoder: JSONDecoder

    private init() {
        self.baseURL = BackendConfig.baseURL
        self.decoder = BackendConfig.decoder
    }

    /// Stream events for a conversation. Returns an AsyncThrowingStream of SSEStreamEvent.
    /// The caller should start this AFTER calling POST /chat/send.
    func streamEvents(conversationId: String) -> AsyncThrowingStream<SSEStreamEvent, Error> {
        let url: URL
        do {
            guard let u = URL(string: "/chat/events/\(conversationId)", relativeTo: baseURL) else {
                #if DEBUG
                print("[SSE] ❌ Failed to construct URL for conversationId: \(conversationId)")
                #endif
                throw StreamError.invalidURL
            }
            url = u
        } catch {
            return AsyncThrowingStream { $0.finish(throwing: error) }
        }

        #if DEBUG
        print("[SSE] 🔌 streamEvents() called — URL: \(url.absoluteString)")
        #endif

        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var request = URLRequest(url: url)
                    request.httpMethod = "GET"
                    request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                    request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
                    request.timeoutInterval = 300

                    #if DEBUG
                    print("[SSE] 📡 Connecting to \(url.absoluteString)...")
                    #endif

                    let (bytes, response) = try await URLSession.shared.bytes(for: request)

                    guard let http = response as? HTTPURLResponse else {
                        #if DEBUG
                        print("[SSE] ❌ Response is not HTTPURLResponse")
                        #endif
                        continuation.finish(throwing: StreamError.badResponse)
                        return
                    }

                    #if DEBUG
                    print("[SSE] ✅ HTTP \(http.statusCode) — Content-Type: \(http.value(forHTTPHeaderField: "Content-Type") ?? "nil")")
                    #endif

                    guard http.statusCode == 200 else {
                        var errorBody = ""
                        for try await line in bytes.lines.prefix(10) {
                            errorBody += line + "\n"
                        }
                        #if DEBUG
                        print("[SSE] ❌ HTTP error \(http.statusCode): \(errorBody)")
                        #endif
                        continuation.finish(throwing: StreamError.httpError(
                            statusCode: http.statusCode,
                            message: errorBody.trimmingCharacters(in: .whitespacesAndNewlines)
                        ))
                        return
                    }

                    // Parse SSE format: "event: {type}\ndata: {json}\n\n"
                    // IMPORTANT: bytes.lines SKIPS empty lines on macOS, so we detect
                    // event boundaries by seeing a new "event:" line when we have
                    // buffered data, rather than relying on empty line delimiters.
                    var currentEventType: String?
                    var dataBuffer = ""
                    var lineCount = 0
                    var streamFinished = false

                    for try await line in bytes.lines {
                        if Task.isCancelled {
                            #if DEBUG
                            print("[SSE] ⚠️ Task cancelled at line \(lineCount)")
                            #endif
                            break
                        }
                        if streamFinished { break }
                        lineCount += 1
                        #if DEBUG
                        if lineCount <= 30 || lineCount % 50 == 0 {
                            print("[SSE] 📥 line #\(lineCount): \"\(line.prefix(120))\"")
                        }
                        #endif

                        if line.hasPrefix("event:") {
                            // New event starting — dispatch any buffered event first
                            if !dataBuffer.isEmpty {
                                let eventTypeStr = currentEventType ?? "unknown"
                                let eventType = StreamEventType(rawValue: eventTypeStr) ?? .unknown

                                #if DEBUG
                                print("[SSE] 🎯 Dispatching event: type=\(eventTypeStr)")
                                #endif

                                if eventType != .heartbeat, let jsonData = dataBuffer.data(using: .utf8) {
                                    do {
                                        let eventData = try self.decoder.decode(StreamEventData.self, from: jsonData)
                                        let event = SSEStreamEvent(type: eventType, data: eventData, rawData: dataBuffer)
                                        continuation.yield(event)

                                        if eventType == .done {
                                            #if DEBUG
                                            print("[SSE] 🏁 Done event — closing stream")
                                            #endif
                                            streamFinished = true
                                        }
                                    } catch {
                                        #if DEBUG
                                        print("[SSE] ⚠️ Parse failed '\(eventTypeStr)': \(error)\n  data: \(dataBuffer.prefix(200))")
                                        #endif
                                    }
                                }
                                dataBuffer = ""
                            }
                            // Extract new event type
                            let value = line.hasPrefix("event: ")
                                ? String(line.dropFirst(7))
                                : String(line.dropFirst(6))
                            currentEventType = value.trimmingCharacters(in: .whitespaces)
                        } else if line.hasPrefix("data:") {
                            let value = line.hasPrefix("data: ")
                                ? String(line.dropFirst(6))
                                : String(line.dropFirst(5))
                            if dataBuffer.isEmpty {
                                dataBuffer = value
                            } else {
                                dataBuffer += "\n" + value
                            }
                        } else if line.isEmpty {
                            // Empty line = event boundary (in case some systems DO yield them)
                            if !dataBuffer.isEmpty {
                                let eventTypeStr = currentEventType ?? "unknown"
                                let eventType = StreamEventType(rawValue: eventTypeStr) ?? .unknown
                                if eventType != .heartbeat, let jsonData = dataBuffer.data(using: .utf8) {
                                    do {
                                        let eventData = try self.decoder.decode(StreamEventData.self, from: jsonData)
                                        let event = SSEStreamEvent(type: eventType, data: eventData, rawData: dataBuffer)
                                        continuation.yield(event)
                                        if eventType == .done { streamFinished = true }
                                    } catch {
                                        #if DEBUG
                                        print("[SSE] ⚠️ Parse failed '\(eventTypeStr)': \(error)")
                                        #endif
                                    }
                                }
                                currentEventType = nil
                                dataBuffer = ""
                            }
                        } else if line.hasPrefix(":") {
                            // SSE comment — ignore
                        }
                    }

                    // Flush any remaining buffered event (last event before stream closes)
                    if !dataBuffer.isEmpty && !streamFinished {
                        let eventTypeStr = currentEventType ?? "unknown"
                        let eventType = StreamEventType(rawValue: eventTypeStr) ?? .unknown
                        #if DEBUG
                        print("[SSE] 🎯 Flushing final event: type=\(eventTypeStr)")
                        #endif
                        if eventType != .heartbeat, let jsonData = dataBuffer.data(using: .utf8) {
                            do {
                                let eventData = try self.decoder.decode(StreamEventData.self, from: jsonData)
                                let event = SSEStreamEvent(type: eventType, data: eventData, rawData: dataBuffer)
                                continuation.yield(event)
                            } catch {
                                #if DEBUG
                                print("[SSE] ⚠️ Final parse failed '\(eventTypeStr)': \(error)")
                                #endif
                            }
                        }
                    }

                    #if DEBUG
                    print("[SSE] 🔚 bytes.lines ended after \(lineCount) lines, finished=\(streamFinished)")
                    #endif
                    continuation.finish()

                } catch {
                    #if DEBUG
                    print("[SSE] 💥 Exception: \(error)")
                    #endif
                    if !Task.isCancelled {
                        continuation.finish(throwing: error)
                    } else {
                        continuation.finish()
                    }
                }
            }

            continuation.onTermination = { _ in
                #if DEBUG
                print("[SSE] 🛑 Stream terminated (onTermination callback)")
                #endif
                task.cancel()
            }
        }
    }

    enum StreamError: LocalizedError {
        case invalidURL
        case badResponse
        case httpError(statusCode: Int, message: String)

        var errorDescription: String? {
            switch self {
            case .invalidURL:
                return "Invalid streaming URL"
            case .badResponse:
                return "Bad response from server"
            case .httpError(let code, let message):
                return "Server error (\(code)): \(message)"
            }
        }
    }
}
