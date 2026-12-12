import Foundation
import UniformTypeIdentifiers
import UIKit

@MainActor
final class DownloadManager: NSObject, ObservableObject {
    @Published var downloads: [DownloadRecord] = []
    @Published var pendingRiskyDownload: (url: URL, suggestedFilename: String, reason: String)?

    private var activeTasks: [UUID: URLSessionDownloadTask] = [:]
    private var resumeDataMap: [UUID: Data] = [:]
    private var taskToRecordID: [Int: UUID] = [:]
    private lazy var session: URLSession = {
        let config = URLSessionConfiguration.default
        return URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }()

    static let riskyExtensions: Set<String> = [
        "exe", "msi", "bat", "cmd", "sh", "apk", "dmg", "pkg", "scr", "vbs", "mobileconfig"
    ]

    var downloadsDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("Downloads", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    override init() {
        super.init()
        loadHistory()
    }

    func checkAndStartDownload(url: URL, suggestedFilename: String? = nil, bypassWarning: Bool = false) {
        let name = suggestedFilename?.isEmpty == false ? suggestedFilename! : (url.lastPathComponent.isEmpty ? "download.bin" : url.lastPathComponent)
        let ext = (name as NSString).pathExtension.lowercased()
        if !bypassWarning && Self.riskyExtensions.contains(ext) {
            pendingRiskyDownload = (url, name, "Executable or system configuration file (.\(ext))")
            HapticsManager.shared.warning()
            return
        }
        startDownload(url: url, filename: name)
    }

    func startDownload(url: URL, filename: String) {
        let mime = detectMIME(forFilename: filename)
        let record = DownloadRecord(
            filename: filename,
            sourceURL: url.absoluteString,
            mimeType: mime,
            state: .inProgress
        )
        downloads.insert(record, at: 0)
        let task = session.downloadTask(with: url)
        activeTasks[record.id] = task
        taskToRecordID[task.taskIdentifier] = record.id
        task.resume()
        saveHistory()
        HapticsManager.shared.pop()
    }

    func pauseDownload(id: UUID) {
        guard let task = activeTasks[id] else { return }
        task.cancel { [weak self] data in
            Task { @MainActor in
                guard let self else { return }
                if let data { self.resumeDataMap[id] = data }
                self.activeTasks.removeValue(forKey: id)
                if let idx = self.downloads.firstIndex(where: { $0.id == id }) {
                    self.downloads[idx].state = .paused
                    self.saveHistory()
                }
            }
        }
    }

    func resumeDownload(id: UUID) {
        guard let idx = downloads.firstIndex(where: { $0.id == id }) else { return }
        if let data = resumeDataMap[id] {
            let task = session.downloadTask(withResumeData: data)
            activeTasks[id] = task
            taskToRecordID[task.taskIdentifier] = id
            downloads[idx].state = .inProgress
            task.resume()
        } else if let url = URL(string: downloads[idx].sourceURL) {
            let task = session.downloadTask(with: url)
            activeTasks[id] = task
            taskToRecordID[task.taskIdentifier] = id
            downloads[idx].state = .inProgress
            task.resume()
        }
        saveHistory()
    }

    func saveBlobDownload(filename: String, mime: String, base64: String) {
        guard let data = Data(base64Encoded: base64) else { return }
        let safeName = uniqueFilename(filename.isEmpty ? "blob_file.bin" : filename)
        let dest = downloadsDirectory.appendingPathComponent(safeName)
        do {
            try data.write(to: dest)
            let record = DownloadRecord(
                filename: safeName,
                sourceURL: "blob://local",
                mimeType: mime.isEmpty ? detectMIME(forFilename: safeName) : mime,
                totalBytes: Int64(data.count),
                receivedBytes: Int64(data.count),
                state: .completed,
                localRelativePath: safeName
            )
            downloads.insert(record, at: 0)
            saveHistory()
            HapticsManager.shared.success()
        } catch {}
    }

    func saveExportedData(_ data: Data, filename: String, mime: String) -> URL? {
        let safeName = uniqueFilename(filename)
        let dest = downloadsDirectory.appendingPathComponent(safeName)
        do {
            try data.write(to: dest)
            let record = DownloadRecord(
                filename: safeName,
                sourceURL: "nvirya://export",
                mimeType: mime,
                totalBytes: Int64(data.count),
                receivedBytes: Int64(data.count),
                state: .completed,
                localRelativePath: safeName
            )
            downloads.insert(record, at: 0)
            saveHistory()
            return dest
        } catch {
            return nil
        }
    }

    func renameDownload(id: UUID, newName: String) {
        guard let idx = downloads.firstIndex(where: { $0.id == id }) else { return }
        let clean = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        if let rel = downloads[idx].localRelativePath {
            let oldURL = downloadsDirectory.appendingPathComponent(rel)
            let safeNew = uniqueFilename(clean)
            let newURL = downloadsDirectory.appendingPathComponent(safeNew)
            if (try? FileManager.default.moveItem(at: oldURL, to: newURL)) != nil {
                downloads[idx].localRelativePath = safeNew
                downloads[idx].filename = safeNew
            }
        } else {
            downloads[idx].filename = clean
        }
        saveHistory()
    }

    func deleteDownload(id: UUID) {
        activeTasks[id]?.cancel()
        activeTasks.removeValue(forKey: id)
        if let rec = downloads.first(where: { $0.id == id }), let rel = rec.localRelativePath {
            try? FileManager.default.removeItem(at: downloadsDirectory.appendingPathComponent(rel))
        }
        downloads.removeAll { $0.id == id }
        saveHistory()
    }

    func localFileURL(for record: DownloadRecord) -> URL? {
        guard let rel = record.localRelativePath else { return nil }
        let url = downloadsDirectory.appendingPathComponent(rel)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func detectMIME(forFilename filename: String) -> String {
        let ext = (filename as NSString).pathExtension
        if let utType = UTType(filenameExtension: ext), let mime = utType.preferredMIMEType {
            return mime
        }
        return "application/octet-stream"
    }

    private func uniqueFilename(_ proposed: String) -> String {
        let base = (proposed as NSString).deletingPathExtension
        let ext = (proposed as NSString).pathExtension
        var candidate = proposed
        var counter = 1
        while FileManager.default.fileExists(atPath: downloadsDirectory.appendingPathComponent(candidate).path) {
            candidate = ext.isEmpty ? "\(base) (\(counter))" : "\(base) (\(counter)).\(ext)"
            counter += 1
        }
        return candidate
    }

    private var historyURL: URL {
        downloadsDirectory.appendingPathComponent(".downloads_history.json")
    }

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(downloads) {
            try? data.write(to: historyURL)
        }
    }

    private func loadHistory() {
        if let data = try? Data(contentsOf: historyURL),
           let decoded = try? JSONDecoder().decode([DownloadRecord].self, from: data) {
            downloads = decoded
        }
    }
}

extension DownloadManager: URLSessionDownloadDelegate {
    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        let taskID = downloadTask.taskIdentifier
        Task { @MainActor in
            guard let recordID = self.taskToRecordID[taskID],
                  let idx = self.downloads.firstIndex(where: { $0.id == recordID }) else { return }
            self.downloads[idx].receivedBytes = totalBytesWritten
            self.downloads[idx].totalBytes = totalBytesExpectedToWrite
        }
    }

    nonisolated func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let taskID = downloadTask.taskIdentifier
        let mime = downloadTask.response?.mimeType
        let tempCopy = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try? FileManager.default.copyItem(at: location, to: tempCopy)
        Task { @MainActor in
            guard let recordID = self.taskToRecordID[taskID],
                  let idx = self.downloads.firstIndex(where: { $0.id == recordID }) else {
                try? FileManager.default.removeItem(at: tempCopy)
                return
            }
            let safeName = self.uniqueFilename(self.downloads[idx].filename)
            let dest = self.downloadsDirectory.appendingPathComponent(safeName)
            do {
                try FileManager.default.moveItem(at: tempCopy, to: dest)
                let attrs = try? FileManager.default.attributesOfItem(atPath: dest.path)
                let size = (attrs?[.size] as? Int64) ?? self.downloads[idx].receivedBytes
                self.downloads[idx].filename = safeName
                self.downloads[idx].localRelativePath = safeName
                self.downloads[idx].totalBytes = size
                self.downloads[idx].receivedBytes = size
                if let mime, !mime.isEmpty { self.downloads[idx].mimeType = mime }
                self.downloads[idx].state = .completed
                HapticsManager.shared.success()
            } catch {
                self.downloads[idx].state = .failed
            }
            self.activeTasks.removeValue(forKey: recordID)
            self.taskToRecordID.removeValue(forKey: taskID)
            self.saveHistory()
        }
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard error != nil else { return }
        let taskID = task.taskIdentifier
        Task { @MainActor in
            guard let recordID = self.taskToRecordID[taskID],
                  let idx = self.downloads.firstIndex(where: { $0.id == recordID }) else { return }
            if self.downloads[idx].state != .paused {
                self.downloads[idx].state = .failed
            }
            self.activeTasks.removeValue(forKey: recordID)
            self.taskToRecordID.removeValue(forKey: taskID)
            self.saveHistory()
        }
    }
}
