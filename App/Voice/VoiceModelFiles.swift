import Foundation
import CryptoKit
import CTinyASR

/// Pinned data files only. The executable recognizer is linked into the main app.
enum VoiceModelFiles {
    struct Asset: Sendable {
        let name: String
        let bytes: Int
        let expanded: Int
        let digest: String
    }

    static let revision = "c2e03f26442ab2e4b9e14c3919a85eede2f86d84"
    static let assets = [
        Asset(name: "zh.tzf", bytes: 37_248_441, expanded: 49_852_403,
              digest: "77e634e6b16298862169df056b9f279dc9d4fd13f982eccc4f690c86a35e1bdd"),
        Asset(name: "silero_vad.onnx", bytes: 1_936_861, expanded: 2_204_103,
              digest: "f6f4407b41e05e277e7f5cfd9b9ae957b1dfe763c6076a934734c0b448e09b31")
    ]
    static let base = URL.applicationSupportDirectory.appendingPathComponent("ScritaVoice", isDirectory: true)
    static let directory = base.appendingPathComponent(revision, isDirectory: true)
    static var model: URL { directory.appendingPathComponent(assets[0].name) }
    static var vad: URL { directory.appendingPathComponent(assets[1].name) }

    static var ready: Bool {
        assets.allSatisfy { asset in
            let file = directory.appendingPathComponent(asset.name)
            return (try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize) == asset.expanded
        }
    }

    enum Failure: Error { case badResponse, corrupt }

    // This ephemeral session serves the single installer only. Keep progress
    // observation independent of the download delegate that owns the temp file.
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 300
        return URLSession(configuration: config)
    }()

    static func install(progress: @escaping @Sendable (Double) -> Void) async throws {
        let fm = FileManager.default
        var root = base
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try root.setResourceValues(flags)
        let staging = root.appendingPathComponent("installing", isDirectory: true)
        if fm.fileExists(atPath: staging.path) { try fm.removeItem(at: staging) }
        try fm.createDirectory(at: staging, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: staging) }

        let total = Double(assets.reduce(0) { $0 + $1.bytes })
        var downloaded = 0
        for asset in assets {
            try Task.checkCancellation()
            let url = URL(string: "https://raw.githubusercontent.com/dkaraush/tinyasr/\(revision)/models/\(asset.name).gz")!
            let meter = Task { [downloaded] in
                while !Task.isCancelled {
                    do { try await Task.sleep(for: .milliseconds(200)) } catch { return }
                    let tasks: [URLSessionTask] = await withCheckedContinuation { continuation in
                        session.getAllTasks { continuation.resume(returning: $0) }
                    }
                    for task in tasks where task.originalRequest?.url == url {
                        let bytes = task.countOfBytesReceived
                        if bytes > asset.bytes || task.countOfBytesExpectedToReceive > asset.bytes {
                            task.cancel()
                            return
                        }
                        progress((Double(downloaded) + Double(bytes)) / total)
                    }
                }
            }
            defer { meter.cancel() }
            let (archive, response) = try await session.download(from: url)
            meter.cancel()
            defer { try? fm.removeItem(at: archive) }
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  response.url == url,
                  try archive.resourceValues(forKeys: [.fileSizeKey]).fileSize == asset.bytes
            else { throw Failure.badResponse }
            let target = staging.appendingPathComponent(asset.name)
            try expand(archive, to: target, expected: asset)
            downloaded += asset.bytes
            progress(Double(downloaded) / total)
        }
        try Task.checkCancellation()
        if fm.fileExists(atPath: directory.path) { try fm.removeItem(at: directory) }
        try fm.moveItem(at: staging, to: directory)
    }

    private static func expand(_ archive: URL, to file: URL, expected: Asset) throws {
        guard let input = gzopen(archive.path, "rb") else { throw Failure.corrupt }
        defer { gzclose(input) }
        guard FileManager.default.createFile(atPath: file.path, contents: nil) else { throw Failure.corrupt }
        let output = try FileHandle(forWritingTo: file)
        defer { try? output.close() }
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        var hash = SHA256()
        var length = 0
        while true {
            try Task.checkCancellation()
            let size = buffer.withUnsafeMutableBytes { raw in
                Int(gzread(input, raw.baseAddress, UInt32(raw.count)))
            }
            guard size >= 0, length + size <= expected.expanded else { throw Failure.corrupt }
            if size == 0 { break }
            let block = Data(buffer.prefix(size))
            hash.update(data: block)
            try output.write(contentsOf: block)
            length += size
        }
        let actual = hash.finalize().map { String(format: "%02x", $0) }.joined()
        guard length == expected.expanded, actual == expected.digest else { throw Failure.corrupt }
    }
}
