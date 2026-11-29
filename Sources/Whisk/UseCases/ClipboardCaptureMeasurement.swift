// SPDX-License-Identifier: GPL-3.0-or-later

/// Only produced for an authorized, successfully saved capture. File paths
/// travel to the metadata worker, never to the persisted counters.
struct ClipboardCaptureMeasurement {
    enum Size {
        case bytes(UInt64)
        case files([String])
    }

    let appID: String
    let appName: String
    let size: Size

    init?(snapshot: PasteboardSnapshot, item: ClipboardItem) {
        guard let source = snapshot.source, source.origin == .observedApplication,
            let appID = source.bundleID, !appID.isEmpty, item.secretMatch == nil
        else { return nil }

        self.appID = appID
        appName = source.name ?? appID
        switch snapshot.payload {
        case .text(let text): size = .bytes(UInt64(snapshot.rtf?.count ?? text.utf8.count))
        case .link(let url): size = .bytes(UInt64(url.absoluteString.utf8.count))
        case .image(let data): size = .bytes(UInt64(data.count))
        case .storedImage(let reference): size = .bytes(UInt64(clamping: reference.byteCount))
        case .fileReferences(let paths): size = .files(paths)
        }
    }
}
