import Foundation
import UniformTypeIdentifiers

// MARK: - File Category

enum FileCategory: String, Codable, Hashable, CaseIterable, Sendable {
    case image
    case document
    case code
    case audio
    case video
    case archive
    case other
    
    var systemImage: String {
        switch self {
        case .image: return "photo"
        case .document: return "doc.richtext"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .audio: return "waveform"
        case .video: return "film"
        case .archive: return "archivebox"
        case .other: return "doc"
        }
    }
    
    static func from(mimeType: String, filename: String) -> FileCategory {
        if mimeType.hasPrefix("image/") { return .image }
        if mimeType.hasPrefix("audio/") { return .audio }
        if mimeType.hasPrefix("video/") { return .video }
        
        let ext = (filename as NSString).pathExtension.lowercased()
        let codeExtensions = Set(["swift", "py", "js", "ts", "jsx", "tsx", "java", "kt", "go",
                                   "rs", "c", "cpp", "h", "hpp", "cs", "rb", "php", "sh", "bash",
                                   "zsh", "yaml", "yml", "toml", "ini", "cfg", "conf", "xml",
                                   "html", "css", "scss", "less", "sql", "r", "m", "mm"])
        if codeExtensions.contains(ext) { return .code }
        
        let archiveExtensions = Set(["zip", "tar", "gz", "bz2", "xz", "7z", "rar", "dmg", "iso"])
        if archiveExtensions.contains(ext) { return .archive }
        
        let docMimes = ["pdf", "word", "document", "spreadsheet", "presentation", "rtf", "epub"]
        if docMimes.contains(where: { mimeType.contains($0) }) { return .document }
        
        if mimeType.hasPrefix("text/") { return .code }
        
        return .other
    }
}

// MARK: - Upload State

enum UploadState: String, Hashable, Sendable {
    case pending
    case uploading
    case processing
    case ready
    case failed
}

// MARK: - Pending Attachment (for input capsule, before message is sent)

struct PendingAttachment: Identifiable, Hashable, Sendable {
    let id: UUID
    let url: URL
    let fileName: String
    let fileSize: Int64
    let mimeType: String
    let fileCategory: FileCategory
    
    /// Backend file ID (set after upload completes)
    var backendFileId: String?
    /// Upload progress (0.0 to 1.0)
    var uploadProgress: Double = 0.0
    /// Current upload state
    var uploadState: UploadState = .pending
    
    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }
    
    var fileExtension: String {
        url.pathExtension
    }
    
    init(url: URL) {
        self.id = UUID()
        self.url = url
        self.fileName = url.lastPathComponent
        self.fileSize = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? 0
        self.mimeType = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        self.fileCategory = FileCategory.from(mimeType: self.mimeType, filename: self.fileName)
    }
    
    // Hashable conformance (by id only)
    static func == (lhs: PendingAttachment, rhs: PendingAttachment) -> Bool {
        lhs.id == rhs.id
    }
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

// MARK: - File Attachment (for messages in chat history)

struct FileAttachment: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let filename: String
    let mimeType: String
    let fileSize: Int64
    let category: FileCategory
    let processingStatus: String
    
    /// Local cached file URL (downloaded from backend)
    var localURL: URL?
    
    var fileExtension: String {
        (filename as NSString).pathExtension
    }
    
    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file)
    }
    
    enum CodingKeys: String, CodingKey {
        case id, filename, category
        case mimeType = "mime_type"
        case fileSize = "file_size"
        case processingStatus = "processing_status"
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        filename = try container.decode(String.self, forKey: .filename)
        mimeType = try container.decode(String.self, forKey: .mimeType)
        fileSize = try container.decode(Int64.self, forKey: .fileSize)
        category = try container.decode(FileCategory.self, forKey: .category)
        processingStatus = try container.decode(String.self, forKey: .processingStatus)
        localURL = nil
    }
    
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(filename, forKey: .filename)
        try container.encode(mimeType, forKey: .mimeType)
        try container.encode(fileSize, forKey: .fileSize)
        try container.encode(category, forKey: .category)
        try container.encode(processingStatus, forKey: .processingStatus)
    }
    
    init(id: String, filename: String, mimeType: String, fileSize: Int64, category: FileCategory, processingStatus: String = "ready", localURL: URL? = nil) {
        self.id = id
        self.filename = filename
        self.mimeType = mimeType
        self.fileSize = fileSize
        self.category = category
        self.processingStatus = processingStatus
        self.localURL = localURL
    }
}
