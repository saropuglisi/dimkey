import AppKit
import Darwin

// Keep the lock open for the lifetime of the process. macOS releases it on exit,
// including after a crash. The temporary directory is shared by this user's launches.
let lockPath = FileManager.default.temporaryDirectory
    .appendingPathComponent("io.github.saropuglisi.dimkey.lock").path
let instanceLock = open(lockPath, O_CREAT | O_RDWR | O_NOFOLLOW | O_CLOEXEC, 0o600)
guard instanceLock >= 0 else {
    perror("DimKey instance lock")
    exit(EXIT_FAILURE)
}
if flock(instanceLock, LOCK_EX | LOCK_NB) != 0 {
    let lockError = errno
    if lockError == EWOULDBLOCK {
        if let bundleID = Bundle.main.bundleIdentifier {
            NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .first { $0.processIdentifier != getpid() }?
                .activate(options: [])
        }
        exit(EXIT_SUCCESS)
    }
    errno = lockError
    perror("DimKey instance lock")
    exit(EXIT_FAILURE)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
