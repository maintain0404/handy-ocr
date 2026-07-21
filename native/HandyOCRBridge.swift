import AppKit
import Foundation
import Vision

enum BridgeError: LocalizedError {
    case invalidArguments
    case imageCouldNotBeRead
    case noText

    var errorDescription: String? {
        switch self {
        case .invalidArguments:
            return "The native bridge received invalid arguments."
        case .imageCouldNotBeRead:
            return "The captured image could not be read."
        case .noText:
            return "No text was found in the captured region."
        }
    }
}

func writeStandardOutput(_ text: String) {
    FileHandle.standardOutput.write(Data(text.utf8))
}

func writeStandardError(_ text: String) {
    FileHandle.standardError.write(Data((text + "\n").utf8))
}

func activateAsAccessoryApp() {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.activate(ignoringOtherApps: true)
}

func recognizeText(at path: String) throws -> String {
    let url = URL(fileURLWithPath: path)
    guard NSImage(contentsOf: url) != nil else {
        throw BridgeError.imageCouldNotBeRead
    }

    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = true
    request.recognitionLanguages = ["ko-KR", "en-US"]

    let handler = VNImageRequestHandler(url: url, options: [:])
    try handler.perform([request])

    let observations = request.results ?? []
    let sorted = observations.sorted { lhs, rhs in
        let verticalDifference = abs(lhs.boundingBox.midY - rhs.boundingBox.midY)
        if verticalDifference < 0.015 {
            return lhs.boundingBox.minX < rhs.boundingBox.minX
        }
        return lhs.boundingBox.midY > rhs.boundingBox.midY
    }

    let lines = sorted.compactMap { observation in
        observation.topCandidates(1).first?.string
    }
    let text = lines
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }
        .joined(separator: "\n")
        .trimmingCharacters(in: .whitespacesAndNewlines)

    guard !text.isEmpty else {
        throw BridgeError.noText
    }
    return text
}

func showAlert(title: String, message: String, style: NSAlert.Style) {
    activateAsAccessoryApp()
    let alert = NSAlert()
    alert.messageText = title
    alert.informativeText = message
    alert.alertStyle = style
    alert.addButton(withTitle: "OK")
    alert.runModal()
}

func editShortcut(current: String) -> String? {
    activateAsAccessoryApp()

    let alert = NSAlert()
    alert.messageText = "Handy OCR Settings"
    alert.informativeText = """
    Enter the global shortcut used to start a region capture.
    Examples: cmd+shift+2, cmd+option+O
    """
    alert.alertStyle = .informational
    alert.addButton(withTitle: "Save")
    alert.addButton(withTitle: "Cancel")

    let container = NSView(frame: NSRect(x: 0, y: 0, width: 340, height: 52))
    let label = NSTextField(labelWithString: "Global shortcut")
    label.frame = NSRect(x: 0, y: 31, width: 340, height: 18)

    let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 340, height: 26))
    field.stringValue = current
    field.placeholderString = "cmd+shift+2"
    field.usesSingleLineMode = true

    container.addSubview(label)
    container.addSubview(field)
    alert.accessoryView = container
    alert.window.initialFirstResponder = field

    guard alert.runModal() == .alertFirstButtonReturn else {
        return nil
    }

    let value = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
    return value.isEmpty ? nil : value
}

do {
    let arguments = CommandLine.arguments
    guard arguments.count >= 2 else {
        throw BridgeError.invalidArguments
    }

    switch arguments[1] {
    case "ocr":
        guard arguments.count == 3 else { throw BridgeError.invalidArguments }
        writeStandardOutput(try recognizeText(at: arguments[2]))
    case "alert":
        guard arguments.count == 5 else { throw BridgeError.invalidArguments }
        let style: NSAlert.Style = arguments[2] == "success" ? .informational : .critical
        showAlert(title: arguments[3], message: arguments[4], style: style)
    case "settings":
        guard arguments.count == 3 else { throw BridgeError.invalidArguments }
        if let shortcut = editShortcut(current: arguments[2]) {
            writeStandardOutput(shortcut)
        } else {
            exit(2)
        }
    default:
        throw BridgeError.invalidArguments
    }
} catch {
    writeStandardError(error.localizedDescription)
    exit(1)
}
