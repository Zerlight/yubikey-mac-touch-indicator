import Foundation

// Track the bundle itself so renames and moves outside the Trash preserve registration.
@MainActor
final class BundleWatcher {
    private let source: DispatchSourceFileSystemObject

    init?(_ url: URL, onTrash: @escaping @MainActor () -> Void) {
        let fd = open(url.path, O_EVTONLY)
        guard fd >= 0 else { return nil }
        let trash = try? FileManager.default.url(for: .trashDirectory, in: .userDomainMask,
                                                  appropriateFor: url, create: false)
        source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .rename, queue: .main)
        source.setCancelHandler { close(fd) }
        source.setEventHandler {
            var path = [CChar](repeating: 0, count: Int(MAXPATHLEN))
            guard fcntl(fd, F_GETPATH, &path) == 0 else { return }
            let destination = URL(fileURLWithPath: String(cString: path))
            if destination.deletingLastPathComponent().path == trash?.path {
                onTrash()
                return
            }
            var relation = FileManager.URLRelationship.other
            try? FileManager.default.getRelationship(&relation, of: .trashDirectory, in: [], toItemAt: destination)
            if relation == .contains { onTrash() }
        }
        source.resume()
    }

    deinit { source.cancel() }
}
