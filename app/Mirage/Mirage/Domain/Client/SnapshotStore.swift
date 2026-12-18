// Domain/Client/SnapshotStore.swift
// Mirage

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Keeps snapshots as small JPEGs in Caches: losing them only costs a placeholder until the next session.
final class FileSnapshotStore: SnapshotStoreProtocol {
    private let directory: URL

    init(directory: URL = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "Snapshots")) {
        self.directory = directory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func loadAll() -> [String: CGImage] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        var images: [String: CGImage] = [:]
        for file in files where file.pathExtension == "jpg" {
            guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { continue }
            images[file.deletingPathExtension().lastPathComponent] = image
        }
        return images
    }

    func save(_ image: CGImage, for hostID: String) {
        let url = url(for: hostID)
        DispatchQueue.global(qos: .utility).async {
            guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else { return }
            CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.75] as CFDictionary)
            CGImageDestinationFinalize(destination)
        }
    }

    func remove(hostID: String) {
        try? FileManager.default.removeItem(at: url(for: hostID))
    }

    private func url(for hostID: String) -> URL {
        directory.appending(path: "\(hostID.filter { $0.isLetter || $0.isNumber }).jpg")
    }
}
