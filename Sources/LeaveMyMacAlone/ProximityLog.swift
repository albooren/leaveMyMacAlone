import Foundation

/// Signal readings for tuning, in ~/Library/Logs/LeaveMyMacAlone/proximity.log. Compiled in
/// only with -D PROXIMITY_LOG (see bundle.sh); a published build records nothing.
@MainActor
enum ProximityLog {
    #if PROXIMITY_LOG
    private static let file: FileHandle? = {
        let folder = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/LeaveMyMacAlone")
        let url = folder.appendingPathComponent("proximity.log")
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            if !FileManager.default.fileExists(atPath: url.path) {
                FileManager.default.createFile(atPath: url.path, contents: nil)
            }
            let handle = try FileHandle(forWritingTo: url)
            try handle.seekToEnd()
            return handle
        } catch {
            NSLog("ProximityLog: \(error)")
            return nil
        }
    }()
    #endif

    static func write(_ line: @autoclosure () -> String) {
        #if PROXIMITY_LOG
        let time = String(format: "%.1f", Date().timeIntervalSince1970)
        try? file?.write(contentsOf: Data("\(time) \(line())\n".utf8))
        #endif
    }
}
