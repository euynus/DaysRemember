import CryptoKit
import Darwin
import Foundation
import Synchronization

/// Local-only Codable context. Backups and CloudKit payloads keep their portable format.
final class PhotoFileStore: Sendable {
    static let codingKey = CodingUserInfoKey(rawValue: "DaysRemember.PhotoFileStore")!
    static let repairKey = CodingUserInfoKey(rawValue: "DaysRemember.RepairPhotoFiles")!
    static let deferredKey = CodingUserInfoKey(rawValue: "DaysRemember.DeferredPhotoFiles")!
    let directory: URL

    /// Collects photo references during a metadata-only decode instead of reading files.
    final class DeferredReferences: Sendable {
        private let references = Mutex<[String: String]>([:])
        var byDayID: [String: String] { references.withLock { $0 } }
        func record(_ reference: String, for id: String) { references.withLock { $0[id] = reference } }
    }
    private let cached = Mutex<[String: (reference: String, data: Data, stamp: FileStamp)]>([:])

    private struct FileStamp: Equatable {
        let number: UInt64
        let size: Int64
        let modifiedSeconds: Int
        let modifiedNanoseconds: Int
        let changedSeconds: Int
        let changedNanoseconds: Int

        init(url: URL) throws {
            // One stat keeps the per-photo cache check cheap and rejects symlink references.
            var value = stat()
            let result = url.withUnsafeFileSystemRepresentation { path in
                path.map { lstat($0, &value) } ?? -1
            }
            guard result == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
            guard value.st_mode & S_IFMT == S_IFREG else { throw CocoaError(.fileReadCorruptFile) }
            number = value.st_ino
            size = value.st_size
            modifiedSeconds = value.st_mtimespec.tv_sec
            modifiedNanoseconds = value.st_mtimespec.tv_nsec
            changedSeconds = value.st_ctimespec.tv_sec
            changedNanoseconds = value.st_ctimespec.tv_nsec
        }
    }

    init(directory: URL) { self.directory = directory }

    private var unreadableDirectory: URL { directory.appending(path: "Unreadable", directoryHint: .isDirectory) }
    var hasUnreadablePhotos: Bool { FileManager.default.fileExists(atPath: unreadableDirectory.path(percentEncoded: false)) }

    func removeUnreadablePhotos() throws {
        do {
            try FileManager.default.removeItem(at: unreadableDirectory)
        } catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileNoSuchFileError {
            // A library that has never needed a repair has no quarantined photos.
        }
    }

    func encoder(repairCorruptFiles: Bool = false) -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        encoder.userInfo[Self.codingKey] = self
        encoder.userInfo[Self.repairKey] = repairCorruptFiles
        return encoder
    }

    func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.userInfo[Self.codingKey] = self
        return decoder
    }

    /// Decodes file-backed photos as `nil` and records their references for `data(for:id:)`.
    /// Inline photos still decode in place.
    func metadataDecoder(collecting references: DeferredReferences) -> JSONDecoder {
        let decoder = decoder()
        decoder.userInfo[Self.deferredKey] = references
        return decoder
    }

    func reference(for data: Data, id: String, repairCorruptFiles: Bool = false) throws -> String {
        if let entry = cached.withLock({ $0[id] }), entry.data.hasSameBytes(as: data),
           (try? FileStamp(url: directory.appending(path: entry.reference))) == entry.stamp {
            return entry.reference
        }
        let reference = Self.digest(data) + ".photo"
        let url = directory.appending(path: reference)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) {
            let stamp = try FileStamp(url: url)
            let existing = try Data(contentsOf: url)
            guard try FileStamp(url: url) == stamp else { throw CocoaError(.fileReadCorruptFile) }
            if existing != data {
                guard repairCorruptFiles else { throw CocoaError(.fileReadCorruptFile) }
                let retained = unreadableDirectory
                try FileManager.default.createDirectory(at: retained, withIntermediateDirectories: true)
                try existing.write(to: retained.appending(path: UUID().uuidString + ".photo"), options: .atomic)
                try data.write(to: url, options: .atomic)
                _ = try self.data(for: reference, id: id)
            } else {
                cached.withLock { $0[id] = (reference, data, stamp) }
            }
        } else {
            if cached.withLock({ $0[id]?.reference }) == reference && !repairCorruptFiles {
                throw CocoaError(.fileReadNoSuchFile)
            }
            // Publish the immutable photo before metadata can reference it.
            try data.write(to: url, options: .atomic)
            _ = try self.data(for: reference, id: id)
        }
        return reference
    }

    func data(for reference: String, id: String) throws -> Data {
        guard Self.isValidReference(reference) else { throw CocoaError(.fileReadCorruptFile) }
        let url = directory.appending(path: reference)
        let stamp = try FileStamp(url: url)
        let data = try Data(contentsOf: url)
        guard Self.digest(data) + ".photo" == reference else { throw CocoaError(.fileReadCorruptFile) }
        guard try FileStamp(url: url) == stamp else { throw CocoaError(.fileReadCorruptFile) }
        cached.withLock { $0[id] = (reference, data, stamp) }
        return data
    }

    /// Deletes the photo files that none of `documents`, records encoded with this store, refers
    /// to. A document that can't be parsed stops the sweep before anything is deleted.
    func removeFiles(unreferencedBy documents: [Data]) throws {
        var referenced = Set<String>()
        for document in documents {
            Self.collectReferences(in: try JSONSerialization.jsonObject(with: document, options: .fragmentsAllowed),
                                   into: &referenced)
        }
        guard FileManager.default.fileExists(atPath: directory.path(percentEncoded: false)) else { return }
        for url in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            let reference = url.lastPathComponent
            guard Self.isValidReference(reference), !referenced.contains(reference) else { continue }
            try FileManager.default.removeItem(at: url)
            // A cached entry for a missing file reads as damage when the photo is saved again.
            cached.withLock { entries in entries = entries.filter { $0.value.reference != reference } }
        }
    }

    private static func collectReferences(in object: Any, into references: inout Set<String>) {
        if let dictionary = object as? [String: Any] {
            if let reference = dictionary["photoFile"] as? String { references.insert(reference) }
            for value in dictionary.values { collectReferences(in: value, into: &references) }
        } else if let array = object as? [Any] {
            for value in array { collectReferences(in: value, into: &references) }
        }
    }

    func originalFiles() throws -> [String: Data] {
        guard FileManager.default.fileExists(atPath: directory.path(percentEncoded: false)) else { return [:] }
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        var original = try Dictionary(uniqueKeysWithValues: files.filter { Self.isValidReference($0.lastPathComponent) }.map {
            ("photos/" + $0.lastPathComponent, try Data(contentsOf: $0))
        })
        if hasUnreadablePhotos {
            for file in try FileManager.default.contentsOfDirectory(at: unreadableDirectory, includingPropertiesForKeys: nil)
                where file.pathExtension == "photo" {
                original["photos/unreadable/" + file.lastPathComponent] = try Data(contentsOf: file)
            }
        }
        return original
    }

    private static func isValidReference(_ reference: String) -> Bool {
        reference.count == 70 && reference.hasSuffix(".photo")
            && reference.prefix(64).utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    private static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
