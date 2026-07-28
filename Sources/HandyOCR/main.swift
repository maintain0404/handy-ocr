import AppKit
import Carbon
import Foundation
import Vision

private let defaultShortcut = "cmd+shift+2"
private let hotKeySignature: OSType = 0x484F4352 // "HOCR"
private let hotKeyIdentifier: UInt32 = 1

enum HandyOCRError: LocalizedError {
    case captureCancelled
    case emptyCapture
    case noText
    case clipboardUnavailable

    var errorDescription: String? {
        switch self {
        case .captureCancelled:
            return "Screen capture was canceled or did not complete."
        case .emptyCapture:
            return "The captured image is empty."
        case .noText:
            return "No text was found in the captured region."
        case .clipboardUnavailable:
            return "Text could not be written to the clipboard."
        }
    }
}

struct Shortcut: Equatable {
    let key: String
    let keyCode: UInt32
    let modifiers: UInt32

    private static let keyCodes: [String: UInt32] = [
        "a": 0, "b": 11, "c": 8, "d": 2, "e": 14, "f": 3, "g": 5,
        "h": 4, "i": 34, "j": 38, "k": 40, "l": 37, "m": 46, "n": 45,
        "o": 31, "p": 35, "q": 12, "r": 15, "s": 1, "t": 17, "u": 32,
        "v": 9, "w": 13, "x": 7, "y": 16, "z": 6,
        "0": 29, "1": 18, "2": 19, "3": 20, "4": 21,
        "5": 23, "6": 22, "7": 26, "8": 28, "9": 25,
        "-": 27, "=": 24, "[": 33, "]": 30, ";": 41, "'": 39,
        ",": 43, ".": 47, "/": 44, "`": 50, "space": 49,
    ]

    static func parse(_ input: String) throws -> Shortcut {
        let normalized = input
            .lowercased()
            .replacingOccurrences(of: "⌘", with: "cmd+")
            .replacingOccurrences(of: "⇧", with: "shift+")
            .replacingOccurrences(of: "⌥", with: "option+")
            .replacingOccurrences(of: "⌃", with: "control+")
            .replacingOccurrences(of: " ", with: "")
        let tokens = normalized.split(separator: "+").map(String.init).filter { !$0.isEmpty }

        var modifiers: UInt32 = 0
        var key: String?
        for token in tokens {
            switch token {
            case "cmd", "command": modifiers |= UInt32(cmdKey)
            case "shift": modifiers |= UInt32(shiftKey)
            case "option", "alt": modifiers |= UInt32(optionKey)
            case "control", "ctrl": modifiers |= UInt32(controlKey)
            default:
                guard key == nil, Self.keyCodes[token] != nil else {
                    throw ShortcutParseError.invalidFormat
                }
                key = token
            }
        }

        guard modifiers != 0 else { throw ShortcutParseError.missingModifier }
        guard let key, let keyCode = Self.keyCodes[key] else {
            throw ShortcutParseError.unsupportedKey
        }
        return Shortcut(key: key, keyCode: keyCode, modifiers: modifiers)
    }

    var storageValue: String {
        var tokens: [String] = []
        if modifiers & UInt32(cmdKey) != 0 { tokens.append("cmd") }
        if modifiers & UInt32(shiftKey) != 0 { tokens.append("shift") }
        if modifiers & UInt32(optionKey) != 0 { tokens.append("option") }
        if modifiers & UInt32(controlKey) != 0 { tokens.append("control") }
        tokens.append(key)
        return tokens.joined(separator: "+")
    }

    var displayValue: String {
        var display = ""
        if modifiers & UInt32(controlKey) != 0 { display += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { display += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { display += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { display += "⌘" }
        display += key == "space" ? "Space" : key.uppercased()
        return display
    }
}

enum ShortcutParseError: LocalizedError {
    case invalidFormat
    case missingModifier
    case unsupportedKey

    var errorDescription: String? {
        switch self {
        case .invalidFormat:
            return "Enter one key with modifiers, for example cmd+shift+2."
        case .missingModifier:
            return "Include at least one of Command, Shift, Option, or Control."
        case .unsupportedKey:
            return "Use a letter, number, punctuation key, or space."
        }
    }
}

private let globalHotKeyHandler: EventHandlerUPP = { _, _, _ in
    DispatchQueue.main.async {
        HandyOCRAppDelegate.shared?.beginCapture()
    }
    return noErr
}

final class HandyOCRAppDelegate: NSObject, NSApplicationDelegate {
    static weak var shared: HandyOCRAppDelegate?

    private var statusItem: NSStatusItem?
    private var captureMenuItem: NSMenuItem?
    private var hotKeyReference: EventHotKeyRef?
    private var hotKeyHandlerReference: EventHandlerRef?
    private var currentShortcut: Shortcut = try! Shortcut.parse(defaultShortcut)
    private var captureInProgress = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.shared = self
        NSApp.setActivationPolicy(.accessory)
        configureStatusItem()

        let saved = loadShortcut() ?? defaultShortcut
        do {
            currentShortcut = try Shortcut.parse(saved)
            try registerHotKey(currentShortcut)
            updateCaptureMenuItem()
        } catch {
            showAlert(
                title: "Handy OCR Failed to Start",
                message: "The default shortcut could not be registered.\n\n\(error.localizedDescription)",
                style: .critical
            )
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        if let hotKeyReference {
            UnregisterEventHotKey(hotKeyReference)
        }
        if let hotKeyHandlerReference {
            RemoveEventHandler(hotKeyHandlerReference)
        }
    }

    private func configureStatusItem() {
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.image = NSImage(
            systemSymbolName: "text.viewfinder",
            accessibilityDescription: "Handy OCR"
        )
        statusItem.button?.image?.isTemplate = true

        let menu = NSMenu()
        let capture = NSMenuItem(title: "Capture Region", action: #selector(captureFromMenu), keyEquivalent: "")
        capture.target = self
        menu.addItem(capture)
        menu.addItem(NSMenuItem(title: "Settings…", action: #selector(openSettings), keyEquivalent: ""))
        menu.items.last?.target = self
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Quit Handy OCR", action: #selector(quit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        statusItem.menu = menu
        self.statusItem = statusItem
        captureMenuItem = capture
    }

    private func registerHotKey(_ shortcut: Shortcut) throws {
        if hotKeyHandlerReference == nil {
            var eventType = EventTypeSpec(
                eventClass: OSType(kEventClassKeyboard),
                eventKind: UInt32(kEventHotKeyPressed)
            )
            let handlerStatus = InstallEventHandler(
                GetApplicationEventTarget(),
                globalHotKeyHandler,
                1,
                &eventType,
                nil,
                &hotKeyHandlerReference
            )
            guard handlerStatus == noErr else {
                throw NSError(domain: "HandyOCR", code: Int(handlerStatus), userInfo: [
                    NSLocalizedDescriptionKey: "The global shortcut handler could not be installed.",
                ])
            }
        }

        let identifier = EventHotKeyID(signature: hotKeySignature, id: hotKeyIdentifier)
        let status = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.modifiers,
            identifier,
            GetApplicationEventTarget(),
            0,
            &hotKeyReference
        )
        guard status == noErr else {
            throw NSError(domain: "HandyOCR", code: Int(status), userInfo: [
                NSLocalizedDescriptionKey: "The shortcut is already in use or cannot be registered.",
            ])
        }
    }

    private func updateCaptureMenuItem() {
        captureMenuItem?.title = "Capture Region (\(currentShortcut.displayValue))"
    }

    @objc private func captureFromMenu(_ sender: Any?) {
        beginCapture()
    }

    @objc private func openSettings(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = "Handy OCR Settings"
        alert.informativeText = "Enter the global shortcut used to start a region capture.\nExamples: cmd+shift+2, cmd+option+o"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")

        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 340, height: 26))
        field.stringValue = currentShortcut.storageValue
        field.placeholderString = defaultShortcut
        field.usesSingleLineMode = true
        alert.accessoryView = field
        alert.window.initialFirstResponder = field

        activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        do {
            let candidate = try Shortcut.parse(field.stringValue)
            guard candidate != currentShortcut else { return }
            if let hotKeyReference {
                UnregisterEventHotKey(hotKeyReference)
                self.hotKeyReference = nil
            }
            do {
                try registerHotKey(candidate)
            } catch {
                try registerHotKey(currentShortcut)
                throw error
            }
            currentShortcut = candidate
            try saveShortcut(candidate.storageValue)
            updateCaptureMenuItem()
        } catch {
            showAlert(title: "Shortcut Change Failed", message: error.localizedDescription, style: .critical)
        }
    }

    @objc private func quit(_ sender: Any?) {
        NSApp.terminate(nil)
    }

    func beginCapture() {
        guard !captureInProgress else {
            showAlert(
                title: "Capture in Progress",
                message: "Wait for the current capture and OCR operation to finish.",
                style: .warning
            )
            return
        }

        captureInProgress = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result { try Self.captureAndRecognize() }
            DispatchQueue.main.async {
                guard let self else { return }
                self.captureInProgress = false
                switch result {
                case let .success(text):
                    do {
                        try self.copyToPasteboard(text)
                        self.showAlert(
                            title: "OCR Succeeded",
                            message: "The recognized text was copied to the clipboard.\n\n\(Self.preview(text))",
                            style: .informational
                        )
                    } catch {
                        self.showAlert(title: "OCR Failed", message: error.localizedDescription, style: .critical)
                    }
                case let .failure(error):
                    self.showAlert(title: "OCR Failed", message: error.localizedDescription, style: .critical)
                }
            }
        }
    }

    private static func captureAndRecognize() throws -> String {
        let imageURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("handy-ocr-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: imageURL) }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-i", "-x", imageURL.path]
        try process.run()
        process.waitUntilExit()

        guard process.terminationStatus == 0, FileManager.default.fileExists(atPath: imageURL.path) else {
            throw HandyOCRError.captureCancelled
        }
        guard (try? imageURL.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0) ?? 0 > 0 else {
            throw HandyOCRError.emptyCapture
        }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true
        request.recognitionLanguages = ["ko-KR", "en-US"]

        let handler = VNImageRequestHandler(url: imageURL, options: [:])
        try handler.perform([request])

        let observations = (request.results ?? []).sorted { lhs, rhs in
            let verticalDifference = abs(lhs.boundingBox.midY - rhs.boundingBox.midY)
            if verticalDifference < 0.015 {
                return lhs.boundingBox.minX < rhs.boundingBox.minX
            }
            return lhs.boundingBox.midY > rhs.boundingBox.midY
        }
        let text = observations
            .compactMap { $0.topCandidates(1).first?.string }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !text.isEmpty else { throw HandyOCRError.noText }
        return text
    }

    private func copyToPasteboard(_ text: String) throws {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        guard pasteboard.setString(text, forType: .string) else {
            throw HandyOCRError.clipboardUnavailable
        }
    }

    private func showAlert(title: String, message: String, style: NSAlert.Style) {
        activate()
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = style
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    private func activate() {
        NSRunningApplication.current.activate(options: [.activateIgnoringOtherApps])
    }

    private func loadShortcut() -> String? {
        guard let url = shortcutConfigurationURL(), let value = try? String(contentsOf: url, encoding: .utf8) else {
            return nil
        }
        return value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : value
    }

    private func saveShortcut(_ shortcut: String) throws {
        guard let url = shortcutConfigurationURL() else { return }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let data = shortcut.data(using: .utf8) else { return }
        try data.write(to: url, options: .atomic)
    }

    private func shortcutConfigurationURL() -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("HandyOCR", isDirectory: true)
            .appendingPathComponent("shortcut.txt")
    }

    private static func preview(_ text: String, limit: Int = 600) -> String {
        guard text.count > limit else { return text }
        return String(text.prefix(limit)) + "\n…"
    }
}

@main
struct HandyOCRMain {
    static func main() {
        let application = NSApplication.shared
        let delegate = HandyOCRAppDelegate()
        application.delegate = delegate
        application.setActivationPolicy(.accessory)
        application.run()
    }
}
