import Darwin
import Foundation

/// A review is an immutable list of files. Cleaning never enumerates the disk.
struct CleanupPlan: Sendable {
    fileprivate struct File: Sendable {
        let path: String
        let device: dev_t
        let inode: ino_t
        let size: off_t
        let modified: timespec
        let changed: timespec
        let allocated: Int64

        init(path: String, info: stat) {
            self.path = path
            device = info.st_dev
            inode = info.st_ino
            size = info.st_size
            modified = info.st_mtimespec
            changed = info.st_ctimespec
            allocated = info.st_blocks * 512
        }

        func matches(_ info: stat) -> Bool {
            info.st_dev == device && info.st_ino == inode && info.st_size == size
                && info.st_mtimespec.tv_sec == modified.tv_sec
                && info.st_mtimespec.tv_nsec == modified.tv_nsec
                && info.st_ctimespec.tv_sec == changed.tv_sec
                && info.st_ctimespec.tv_nsec == changed.tv_nsec
        }
    }

    fileprivate let files: [File]
    let size: Int64
}

enum CleanupEngine {
    static func scan(_ target: CleanupTarget, now: Date = Date()) -> CleanupPlan {
        let cutoff = target.minimumAge.map { now.timeIntervalSince1970 - $0 }
        var files: [CleanupPlan.File] = []
        var size: Int64 = 0

        for root in target.urls {
            if Task.isCancelled { break }
            // macOS exposes the user temp directory through the /var alias.
            // Expand only the system aliases, never links inside a cleanup root.
            let path = root.path
            let absolute = path.hasPrefix("/var/") || path.hasPrefix("/tmp/") ? "/private" + path : path
            var rootInfo = stat()
            guard fstatat(AT_FDCWD, absolute, &rootInfo, AT_SYMLINK_NOFOLLOW_ANY) == 0,
                  rootInfo.st_mode & S_IFMT == S_IFDIR,
                  let entries = FileManager.default.enumerator(
                    at: URL(fileURLWithPath: absolute, isDirectory: true),
                    includingPropertiesForKeys: [],
                    options: target.minimumAge == nil ? [] : [.skipsPackageDescendants],
                    errorHandler: { _, _ in true }
                  ) else { continue }

            for case let url as URL in entries {
                if Task.isCancelled { break }
                if entries.level == 1 && (target.excludedNames.contains(url.lastPathComponent)
                                           || url.lastPathComponent == ".DS_Store") {
                    entries.skipDescendants()
                    continue
                }
                var info = stat()
                guard fstatat(AT_FDCWD, url.path, &info, AT_SYMLINK_NOFOLLOW_ANY) == 0,
                      info.st_dev == rootInfo.st_dev else {
                    entries.skipDescendants()
                    continue
                }
                guard info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1 else { continue }
                if let cutoff, Double(info.st_mtimespec.tv_sec) +
                    Double(info.st_mtimespec.tv_nsec) / 1e9 >= cutoff { continue }
                let file = CleanupPlan.File(path: url.path, info: info)
                files.append(file)
                size += file.allocated
            }
        }
        return CleanupPlan(files: files, size: size)
    }

    static func clean(_ plan: CleanupPlan) -> CleanupResult {
        var freed: Int64 = 0
        var failures = 0
        for file in plan.files {
            let path = file.path as NSString
            let parent = open(path.deletingLastPathComponent, O_RDONLY | O_DIRECTORY | O_NOFOLLOW_ANY | O_CLOEXEC)
            guard parent >= 0 else {
                failures += 1
                continue
            }
            defer { close(parent) }

            // Use the same directory descriptor for validation and unlink. Never
            // recursively delete a directory, even if it appeared empty at scan time.
            let name = path.lastPathComponent
            var info = stat()
            guard fstatat(parent, name, &info, AT_SYMLINK_NOFOLLOW) == 0,
                  info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1,
                  file.matches(info),
                  unlinkat(parent, name, AT_NODELETEBUSY) == 0 else {
                failures += 1
                continue
            }
            freed += file.allocated
        }
        return CleanupResult(freed: freed, failures: failures)
    }
}
