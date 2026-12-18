// Views/Client/Stream/StreamView+Drop.swift
// Mirage
//
// Files dragged onto a stream from Files or another app go to the Mac's Downloads.

#if os(iOS)
import UIKit
import UniformTypeIdentifiers

extension StreamView: UIDropInteractionDelegate {
    func installDrop() {
        addInteraction(UIDropInteraction(delegate: self))
    }

    func dropInteraction(_ interaction: UIDropInteraction, canHandle session: UIDropSession) -> Bool {
        isInteractive && session.hasItemsConforming(toTypeIdentifiers: [UTType.item.identifier])
    }

    func dropInteraction(_ interaction: UIDropInteraction, sessionDidUpdate session: UIDropSession) -> UIDropProposal {
        UIDropProposal(operation: .copy)
    }

    func dropInteraction(_ interaction: UIDropInteraction, performDrop session: UIDropSession) {
        for item in session.items {
            let provider = item.itemProvider
            // The most specific type keeps the file as it is, rather than converted.
            guard let type = provider.registeredContentTypes.first else { continue }
            let name = provider.suggestedName
            _ = provider.loadFileRepresentation(for: type, openInPlace: false) { [weak self] url, _, _ in
                // The file is gone once this returns, so it's copied aside here.
                guard let url, let copy = try? OutgoingFile.copy(url, name: name.map { Self.fileName($0, type: type) }) else { return }
                DispatchQueue.main.async { self?.onDropFiles([copy]) }
            }
        }
    }

    /// A suggested name often lacks the extension the type implies.
    private static func fileName(_ name: String, type: UTType) -> String {
        guard (name as NSString).pathExtension.isEmpty, let ext = type.preferredFilenameExtension else { return name }
        return "\(name).\(ext)"
    }
}
#endif
