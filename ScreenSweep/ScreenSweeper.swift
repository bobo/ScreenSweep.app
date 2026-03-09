import Foundation

class ScreenSweeper {
    private let desktopURL: URL
    private let defaults = UserDefaults.standard
    private var dirMonitor: DispatchSourceFileSystemObject?
    private var pendingWork: DispatchWorkItem?
    private(set) var cachedLatestScreenshot: URL?
    var onNewScreenshot: ((URL) -> Void)?

    private static let maxAgeKey = "maxAgeDays"
    private static let lastSweepKey = "lastSweepDate"
    private static let lastMovedCountKey = "lastMovedCount"

    var screenshotArchiveURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Pictures")
            .appendingPathComponent("Screenshots")
    }

    var recordingArchiveURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Movies")
            .appendingPathComponent("Screen Recordings")
    }

    var archiveBaseURL: URL { screenshotArchiveURL }

    var maxAgeDays: Int {
        get {
            let val = defaults.integer(forKey: Self.maxAgeKey)
            return val > 0 ? val : 7
        }
        set {
            defaults.set(newValue, forKey: Self.maxAgeKey)
        }
    }

    init() {
        desktopURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Desktop")
        cachedLatestScreenshot = scanLatestScreenshot()
        startMonitoring()
    }

    private func startMonitoring() {
        let fd = open(desktopURL.path, O_EVTONLY)
        guard fd >= 0 else { return }

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: .write,
            queue: .main
        )
        source.setEventHandler { [weak self] in
            self?.checkForNewScreenshot()
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        dirMonitor = source
    }

    private func checkForNewScreenshot() {
        pendingWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            let latest = self.scanLatestScreenshot()
            if let latest = latest, latest != self.cachedLatestScreenshot {
                self.cachedLatestScreenshot = latest
                self.onNewScreenshot?(latest)
            }
        }
        pendingWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: work)
    }

    @discardableResult
    func sweep() -> Int {
        let fm = FileManager.default
        let cutoff = Date().addingTimeInterval(-Double(maxAgeDays) * 86400)

        guard let files = try? fm.contentsOfDirectory(
            at: desktopURL,
            includingPropertiesForKeys: [.creationDateKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }

        var movedCount = 0

        for file in files {
            let type = fileType(file)
            guard type != .other else { continue }

            guard let resourceValues = try? file.resourceValues(forKeys: [.creationDateKey]),
                  let created = resourceValues.creationDate,
                  created < cutoff else { continue }

            let monthFolder = monthString(from: created)
            let baseURL = type == .recording ? recordingArchiveURL : screenshotArchiveURL
            let destination = baseURL.appendingPathComponent(monthFolder)

            do {
                try fm.createDirectory(at: destination, withIntermediateDirectories: true)
                var target = destination.appendingPathComponent(file.lastPathComponent)
                if fm.fileExists(atPath: target.path) {
                    let stem = (file.lastPathComponent as NSString).deletingPathExtension
                    let ext = file.pathExtension
                    target = destination.appendingPathComponent("\(stem)_\(Int(Date().timeIntervalSince1970)).\(ext)")
                }
                try fm.moveItem(at: file, to: target)
                movedCount += 1
            } catch {
                print("Failed to move \(file.lastPathComponent): \(error)")
            }
        }

        defaults.set(Date(), forKey: Self.lastSweepKey)
        defaults.set(movedCount, forKey: Self.lastMovedCountKey)

        return movedCount
    }

    func lastSweepInfo() -> String {
        guard let date = defaults.object(forKey: Self.lastSweepKey) as? Date else {
            return "No sweep yet"
        }
        let count = defaults.integer(forKey: Self.lastMovedCountKey)
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        let relative = formatter.localizedString(for: date, relativeTo: Date())
        return "Last sweep: \(relative) (\(count) moved)"
    }

    private enum FileType {
        case screenshot, recording, other
    }

    private func fileType(_ url: URL) -> FileType {
        let name = url.lastPathComponent
        if (name.hasPrefix("Screenshot") || name.hasPrefix("Skärmavbild"))
            && url.pathExtension.lowercased() == "png" {
            return .screenshot
        }
        if (name.hasPrefix("Screen Recording") || name.hasPrefix("Skärminspelning"))
            && url.pathExtension.lowercased() == "mov" {
            return .recording
        }
        return .other
    }

    func latestScreenshot() -> URL? {
        return cachedLatestScreenshot ?? scanLatestScreenshot()
    }

    private func scanLatestScreenshot() -> URL? {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: desktopURL,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }

        return files
            .filter { fileType($0) == .screenshot }
            .compactMap { url -> (URL, Date)? in
                guard let rv = try? url.resourceValues(forKeys: [.creationDateKey]),
                      let date = rv.creationDate else { return nil }
                return (url, date)
            }
            .sorted { $0.1 > $1.1 }
            .first?.0
    }

    private static let monthFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM"
        return f
    }()

    private func monthString(from date: Date) -> String {
        Self.monthFormatter.string(from: date)
    }
}
