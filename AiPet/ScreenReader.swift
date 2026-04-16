import AppKit
import Vision
import ScreenCaptureKit

class ScreenReader {

    // MARK: - Screenshot using ScreenCaptureKit

    /// Captures a screenshot of the main screen.
    static func captureScreen(completion: @escaping (CGImage?) -> Void) {
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { content, error in
            guard let content = content else {
                DispatchQueue.main.async { completion(nil) }
                return
            }

            // Find the main display
            guard let display = content.displays.first else {
                DispatchQueue.main.async { completion(nil) }
                return
            }

            // Exclude our own app's windows
            let excludedApps = content.applications.filter { $0.bundleIdentifier == Bundle.main.bundleIdentifier }

            let filter = SCContentFilter(display: display, excludingApplications: excludedApps, exceptingWindows: [])
            let config = SCStreamConfiguration()
            let scale = Int(NSScreen.main?.backingScaleFactor ?? 2.0)
            config.width = Int(display.width) * scale
            config.height = Int(display.height) * scale
            config.showsCursor = false

            SCScreenshotManager.captureImage(contentFilter: filter, configuration: config) { image, error in
                DispatchQueue.main.async {
                    completion(image)
                }
            }
        }
    }

    // MARK: - OCR (Vision)

    /// Reads all visible text from the screen using macOS Vision framework.
    static func readScreenText(completion: @escaping (String) -> Void) {
        captureScreen { image in
            guard let image = image else {
                completion("[Could not capture screen]")
                return
            }

            let request = VNRecognizeTextRequest { request, error in
                guard let results = request.results as? [VNRecognizedTextObservation] else {
                    DispatchQueue.main.async { completion("[No text recognized]") }
                    return
                }

                let lines = results
                    .compactMap { $0.topCandidates(1).first?.string }

                DispatchQueue.main.async {
                    if lines.isEmpty {
                        completion("[No visible text on screen]")
                    } else {
                        completion(lines.joined(separator: "\n"))
                    }
                }
            }

            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true

            DispatchQueue.global(qos: .userInitiated).async {
                let handler = VNImageRequestHandler(cgImage: image, options: [:])
                try? handler.perform([request])
            }
        }
    }

    // MARK: - Describe screen

    /// Captures visible window titles to give a summary of what's on screen.
    static func describeScreen(completion: @escaping (String) -> Void) {
        SCShareableContent.getExcludingDesktopWindows(true, onScreenWindowsOnly: true) { content, error in
            DispatchQueue.main.async {
                guard let content = content else {
                    completion("Could not read screen info.")
                    return
                }

                var apps: [String: [String]] = [:]

                for window in content.windows {
                    let ownerName = window.owningApplication?.applicationName ?? "Unknown"
                    let bundleID = window.owningApplication?.bundleIdentifier ?? ""

                    // Skip our own app and system UI
                    if bundleID == Bundle.main.bundleIdentifier { continue }
                    if ownerName == "Window Server" || ownerName == "SystemUIServer" { continue }

                    let title = window.title ?? ""
                    if apps[ownerName] == nil { apps[ownerName] = [] }
                    if !title.isEmpty && !(apps[ownerName]?.contains(title) ?? false) {
                        apps[ownerName]?.append(title)
                    }
                }

                if apps.isEmpty {
                    completion("Your screen looks empty — just the desktop!")
                    return
                }

                var description = "I can see these apps open:\n"
                for (app, windows) in apps.sorted(by: { $0.key < $1.key }) {
                    if windows.isEmpty {
                        description += "• \(app)\n"
                    } else {
                        for win in windows {
                            description += "• \(app): \"\(win)\"\n"
                        }
                    }
                }
                completion(description.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        }
    }

    // MARK: - Summarize what's on screen

    static func summarizeScreen(completion: @escaping (String) -> Void) {
        describeScreen { windowDescription in
            readScreenText { ocrText in
                DispatchQueue.main.async {
                    let trimmedOCR = String(ocrText.prefix(500))
                    let summary = """
                    🖥️ What's on your screen:

                    \(windowDescription)

                    📝 Visible text (sample):
                    \(trimmedOCR)
                    """
                    completion(summary)
                }
            }
        }
    }
}
