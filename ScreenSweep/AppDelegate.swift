import AppKit
import SwiftUI
import Carbon.HIToolbox

class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var sweeper: ScreenSweeper!
    private var timer: Timer?
    private var hotKeyRef: EventHotKeyRef?
    private let toast = ToastWindow()

    func applicationDidFinishLaunching(_ notification: Notification) {
        sweeper = ScreenSweeper()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "camera.viewfinder", accessibilityDescription: "ScreenSweep")
        }

        sweeper.onNewScreenshot = { [weak self] url in
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(url.path, forType: .string)
            self?.toast.show(message: "Copied: \(url.lastPathComponent)")
        }

        buildMenu()
        startTimer()
        sweeper.sweep()
        registerGlobalHotKey()
    }

    private func buildMenu() {
        let menu = NSMenu()

        let lastSweep = sweeper.lastSweepInfo()
        let infoItem = NSMenuItem(title: lastSweep, action: nil, keyEquivalent: "")
        infoItem.isEnabled = false
        menu.addItem(infoItem)

        let copyPath = NSMenuItem(title: "Copy Latest Screenshot Path", action: #selector(copyLatestScreenshotPath), keyEquivalent: "")
        copyPath.target = self
        menu.addItem(copyPath)

        menu.addItem(NSMenuItem.separator())

        let sweepNow = NSMenuItem(title: "Sweep Now", action: #selector(sweepNow), keyEquivalent: "s")
        sweepNow.target = self
        menu.addItem(sweepNow)

        menu.addItem(NSMenuItem.separator())

        let ageMenu = NSMenu()
        for days in [1, 3, 7, 14, 30] {
            let item = NSMenuItem(title: "\(days) day\(days == 1 ? "" : "s")", action: #selector(setMaxAge(_:)), keyEquivalent: "")
            item.target = self
            item.tag = days
            item.state = days == sweeper.maxAgeDays ? .on : .off
            ageMenu.addItem(item)
        }
        let ageItem = NSMenuItem(title: "Move after...", action: nil, keyEquivalent: "")
        ageItem.submenu = ageMenu
        menu.addItem(ageItem)

        menu.addItem(NSMenuItem.separator())

        let openScreenshots = NSMenuItem(title: "Open Screenshots Archive", action: #selector(openScreenshotArchive), keyEquivalent: "")
        openScreenshots.target = self
        menu.addItem(openScreenshots)

        let openRecordings = NSMenuItem(title: "Open Recordings Archive", action: #selector(openRecordingArchive), keyEquivalent: "")
        openRecordings.target = self
        menu.addItem(openRecordings)

        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(title: "Quit ScreenSweep", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    private func startTimer() {
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            self?.sweeper.sweep()
            self?.buildMenu()
        }
    }

    @objc private func sweepNow() {
        let moved = sweeper.sweep()
        buildMenu()

        if let button = statusItem.button {
            let original = button.image
            button.image = NSImage(systemSymbolName: "checkmark.circle", accessibilityDescription: "Done")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                button.image = original
            }
        }

        if moved > 0 {
            sendNotification(moved: moved)
        }
    }

    @objc private func setMaxAge(_ sender: NSMenuItem) {
        sweeper.maxAgeDays = sender.tag
        buildMenu()
    }

    @objc private func openScreenshotArchive() {
        NSWorkspace.shared.open(sweeper.screenshotArchiveURL)
    }

    @objc private func openRecordingArchive() {
        NSWorkspace.shared.open(sweeper.recordingArchiveURL)
    }

    @objc func copyLatestScreenshotPath() {
        guard let url = sweeper.latestScreenshot() else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.path, forType: .string)

        if let button = statusItem.button {
            let original = button.image
            button.image = NSImage(systemSymbolName: "doc.on.clipboard", accessibilityDescription: "Copied")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                button.image = original
            }
        }
    }

    private func registerGlobalHotKey() {
        // Cmd+Shift+S → copy latest screenshot path
        var hotKeyID = EventHotKeyID()
        hotKeyID.signature = OSType(0x53535750) // "SSWP"
        hotKeyID.id = 1

        var eventType = EventTypeSpec()
        eventType.eventClass = OSType(kEventClassKeyboard)
        eventType.eventKind = UInt32(kEventHotKeyPressed)

        let handler: EventHandlerUPP = { _, event, _ -> OSStatus in
            DispatchQueue.main.async {
                let appDelegate = NSApplication.shared.delegate as? AppDelegate
                appDelegate?.copyLatestScreenshotPath()
            }
            return noErr
        }

        InstallEventHandler(GetApplicationEventTarget(), handler, 1, &eventType, nil, nil)

        // Key code 1 = 'S', cmdKey | shiftKey
        RegisterEventHotKey(UInt32(kVK_ANSI_S), UInt32(cmdKey | shiftKey), hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    @objc private func quit() {
        NSApplication.shared.terminate(nil)
    }

    private func sendNotification(moved: Int) {
        let content = UNMutableNotificationContent()
        content.title = "ScreenSweep"
        content.body = "Moved \(moved) screenshot\(moved == 1 ? "" : "s") to archive."
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}

import UserNotifications
