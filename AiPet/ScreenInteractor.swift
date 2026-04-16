import AppKit
import CoreGraphics
import Vision

/// Handles programmatic interaction with the screen: clicking, typing, scrolling,
/// and finding on-screen elements by their text content.
class ScreenInteractor {

    // MARK: - Mouse Actions

    /// Move the mouse cursor to a screen position.
    static func moveMouse(to point: CGPoint) {
        CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)?.post(tap: .cghidEventTap)
    }

    /// Click at a specific screen coordinate.
    static func click(at point: CGPoint) {
        let moveEvent = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)
        moveEvent?.post(tap: .cghidEventTap)

        usleep(50000) // 50ms pause

        let downEvent = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left)
        downEvent?.post(tap: .cghidEventTap)

        usleep(50000)

        let upEvent = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)
        upEvent?.post(tap: .cghidEventTap)
    }

    /// Double-click at a specific screen coordinate.
    static func doubleClick(at point: CGPoint) {
        let moveEvent = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .left)
        moveEvent?.post(tap: .cghidEventTap)

        usleep(50000)

        let down1 = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left)
        down1?.setIntegerValueField(.mouseEventClickState, value: 1)
        down1?.post(tap: .cghidEventTap)

        let up1 = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)
        up1?.setIntegerValueField(.mouseEventClickState, value: 1)
        up1?.post(tap: .cghidEventTap)

        usleep(50000)

        let down2 = CGEvent(mouseEventSource: nil, mouseType: .leftMouseDown, mouseCursorPosition: point, mouseButton: .left)
        down2?.setIntegerValueField(.mouseEventClickState, value: 2)
        down2?.post(tap: .cghidEventTap)

        let up2 = CGEvent(mouseEventSource: nil, mouseType: .leftMouseUp, mouseCursorPosition: point, mouseButton: .left)
        up2?.setIntegerValueField(.mouseEventClickState, value: 2)
        up2?.post(tap: .cghidEventTap)
    }

    /// Right-click at a specific screen coordinate.
    static func rightClick(at point: CGPoint) {
        let moveEvent = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: point, mouseButton: .right)
        moveEvent?.post(tap: .cghidEventTap)

        usleep(50000)

        let downEvent = CGEvent(mouseEventSource: nil, mouseType: .rightMouseDown, mouseCursorPosition: point, mouseButton: .right)
        downEvent?.post(tap: .cghidEventTap)

        usleep(50000)

        let upEvent = CGEvent(mouseEventSource: nil, mouseType: .rightMouseUp, mouseCursorPosition: point, mouseButton: .right)
        upEvent?.post(tap: .cghidEventTap)
    }

    // MARK: - Keyboard Actions

    /// Type a string of text using CGEvents.
    static func typeText(_ text: String) {
        for character in text {
            let source = CGEventSource(stateID: .hidSystemState)

            let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: true)
            keyDown?.keyboardSetUnicodeString(stringLength: 1, unicodeString: Array(String(character).utf16))
            keyDown?.post(tap: .cghidEventTap)

            let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: false)
            keyUp?.keyboardSetUnicodeString(stringLength: 1, unicodeString: Array(String(character).utf16))
            keyUp?.post(tap: .cghidEventTap)

            usleep(30000) // 30ms between keystrokes
        }
    }

    /// Press a key combination (e.g., Cmd+C, Cmd+V).
    static func pressKey(keyCode: CGKeyCode, flags: CGEventFlags = []) {
        let source = CGEventSource(stateID: .hidSystemState)

        let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true)
        keyDown?.flags = flags
        keyDown?.post(tap: .cghidEventTap)

        usleep(50000)

        let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false)
        keyUp?.flags = flags
        keyUp?.post(tap: .cghidEventTap)
    }

    /// Common key shortcuts
    static func pressCopy()  { pressKey(keyCode: 8, flags: .maskCommand) }  // Cmd+C
    static func pressPaste() { pressKey(keyCode: 9, flags: .maskCommand) }  // Cmd+V
    static func pressUndo()  { pressKey(keyCode: 6, flags: .maskCommand) }  // Cmd+Z
    static func pressSelectAll() { pressKey(keyCode: 0, flags: .maskCommand) }  // Cmd+A
    static func pressEnter() { pressKey(keyCode: 36) }
    static func pressEscape() { pressKey(keyCode: 53) }
    static func pressTab() { pressKey(keyCode: 48) }

    // MARK: - Scroll

    /// Scroll at the current mouse position.
    static func scroll(deltaY: Int32, at point: CGPoint? = nil) {
        if let point = point {
            moveMouse(to: point)
            usleep(50000)
        }
        let scrollEvent = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: deltaY, wheel2: 0, wheel3: 0)
        scrollEvent?.post(tap: .cghidEventTap)
    }

    static func scrollUp(lines: Int32 = 3, at point: CGPoint? = nil) {
        scroll(deltaY: lines, at: point)
    }

    static func scrollDown(lines: Int32 = 3, at point: CGPoint? = nil) {
        scroll(deltaY: -lines, at: point)
    }

    // MARK: - Find & Click by text (OCR-based)

    /// Finds on-screen text and clicks on it. Uses Vision OCR to locate the text,
    /// then calculates the center point and clicks.
    static func findAndClick(text searchText: String, completion: @escaping (String) -> Void) {
        // Grab actual screen dimensions in points BEFORE async capture
        let mainScreen = NSScreen.main ?? NSScreen.screens.first
        let screenFrame = mainScreen?.frame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)

        ScreenReader.captureScreen { image in
            guard let image = image else {
                completion("Couldn't capture the screen to find \"\(searchText)\".")
                return
            }

            let request = VNRecognizeTextRequest { request, error in
                guard let results = request.results as? [VNRecognizedTextObservation] else {
                    DispatchQueue.main.async { completion("No text found on screen.") }
                    return
                }

                let loweredSearch = searchText.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)

                // Find observations that contain the search text — try exact, then fuzzy
                var bestMatch: (observation: VNRecognizedTextObservation, range: Range<String.Index>)?

                // Pass 1: exact substring match
                for observation in results {
                    guard let candidate = observation.topCandidates(1).first else { continue }
                    let candidateText = candidate.string.lowercased()

                    if let range = candidateText.range(of: loweredSearch) {
                        bestMatch = (observation, range)
                        break
                    }
                }

                // Pass 2: word-based fuzzy match if exact failed
                if bestMatch == nil {
                    let searchWords = loweredSearch.split(separator: " ")
                    for observation in results {
                        guard let candidate = observation.topCandidates(1).first else { continue }
                        let candidateText = candidate.string.lowercased()
                        let matchCount = searchWords.filter { candidateText.contains($0) }.count
                        if matchCount > 0 && matchCount >= searchWords.count / 2 + 1 {
                            if let range = candidateText.range(of: String(searchWords.first!)) {
                                bestMatch = (observation, range)
                                break
                            }
                        }
                    }
                }

                DispatchQueue.main.async {
                    guard let match = bestMatch else {
                        // Log what was actually visible for debugging
                        let visible = results.compactMap { $0.topCandidates(1).first?.string }.prefix(10).joined(separator: ", ")
                        completion("Couldn't find \"\(searchText)\" on screen. Visible text includes: \(visible)")
                        return
                    }

                    // Get the bounding box of the matched text
                    guard let candidate = match.observation.topCandidates(1).first else {
                        completion("Found the text but couldn't locate it precisely.")
                        return
                    }

                    // Try to get bounding box for the specific substring
                    var clickBox = match.observation.boundingBox
                    if let range = candidate.string.lowercased().range(of: loweredSearch) {
                        if let box = try? candidate.boundingBox(for: range) {
                            clickBox = box.boundingBox
                        }
                    }

                    // Convert from Vision coordinates (bottom-left, normalized 0-1) to screen points
                    let screenW = screenFrame.width
                    let screenH = screenFrame.height

                    let centerX = (clickBox.origin.x + clickBox.width / 2) * screenW
                    // Vision Y is from bottom, screen Y is from top
                    let centerY = (1.0 - (clickBox.origin.y + clickBox.height / 2)) * screenH

                    let clickPoint = CGPoint(x: centerX, y: centerY)

                    // Small delay to ensure any UI is ready
                    usleep(200000)  // 200ms
                    click(at: clickPoint)

                    completion("Clicked on \"\(searchText)\" at (\(Int(centerX)), \(Int(centerY))) ✅")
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

    /// Find all occurrences of text on screen and return their positions.
    static func findTextPositions(text searchText: String, completion: @escaping ([(text: String, x: CGFloat, y: CGFloat)]) -> Void) {
        let mainScreen = NSScreen.main ?? NSScreen.screens.first
        let screenFrame = mainScreen?.frame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)

        ScreenReader.captureScreen { image in
            guard let image = image else {
                completion([])
                return
            }

            let request = VNRecognizeTextRequest { request, error in
                guard let results = request.results as? [VNRecognizedTextObservation] else {
                    DispatchQueue.main.async { completion([]) }
                    return
                }

                let screenW = screenFrame.width
                let screenH = screenFrame.height
                let loweredSearch = searchText.lowercased()
                var positions: [(text: String, x: CGFloat, y: CGFloat)] = []

                for observation in results {
                    guard let candidate = observation.topCandidates(1).first else { continue }
                    if candidate.string.lowercased().contains(loweredSearch) {
                        let box = observation.boundingBox
                        let centerX = (box.origin.x + box.width / 2) * screenW
                        let centerY = (1.0 - (box.origin.y + box.height / 2)) * screenH
                        positions.append((text: candidate.string, x: centerX, y: centerY))
                    }
                }

                DispatchQueue.main.async { completion(positions) }
            }

            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true

            DispatchQueue.global(qos: .userInitiated).async {
                let handler = VNImageRequestHandler(cgImage: image, options: [:])
                try? handler.perform([request])
            }
        }
    }

    // MARK: - Accessibility-based interaction

    /// Get the frontmost application's accessibility element.
    static func getFrontmostApp() -> AXUIElement? {
        guard let frontApp = NSWorkspace.shared.frontmostApplication else { return nil }
        return AXUIElementCreateApplication(frontApp.processIdentifier)
    }

    /// Get the focused window of the frontmost application.
    static func getFocusedWindow() -> AXUIElement? {
        guard let app = getFrontmostApp() else { return nil }
        var focusedWindow: AnyObject?
        AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &focusedWindow)
        return focusedWindow as! AXUIElement?
    }

    /// Get the title of the focused window.
    static func getFocusedWindowTitle() -> String? {
        guard let window = getFocusedWindow() else { return nil }
        var title: AnyObject?
        AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &title)
        return title as? String
    }

    /// Get position and size of the focused window.
    static func getFocusedWindowFrame() -> CGRect? {
        guard let window = getFocusedWindow() else { return nil }
        var posValue: AnyObject?
        var sizeValue: AnyObject?
        AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &posValue)
        AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeValue)

        guard let posVal = posValue, let sizeVal = sizeValue else { return nil }
        var point = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(posVal as! AXValue, .cgPoint, &point)
        AXValueGetValue(sizeVal as! AXValue, .cgSize, &size)
        return CGRect(origin: point, size: size)
    }

    /// Resize/move the focused window.
    static func setFocusedWindowFrame(_ rect: CGRect) -> String {
        guard let window = getFocusedWindow() else {
            return "No focused window found."
        }

        var point = rect.origin
        var size = rect.size
        if let posValue = AXValueCreate(.cgPoint, &point) {
            AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, posValue)
        }
        if let sizeValue = AXValueCreate(.cgSize, &size) {
            AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, sizeValue)
        }
        return "Window moved to (\(Int(rect.origin.x)), \(Int(rect.origin.y))) with size \(Int(rect.width))×\(Int(rect.height)) ✅"
    }

    // MARK: - Window management shortcuts

    /// Move the focused window to the left half of the screen.
    static func tileWindowLeft() -> String {
        guard let screen = NSScreen.main else { return "No screen found." }
        let frame = screen.visibleFrame
        let rect = CGRect(x: frame.origin.x, y: frame.origin.y, width: frame.width / 2, height: frame.height)
        return setFocusedWindowFrame(rect)
    }

    /// Move the focused window to the right half of the screen.
    static func tileWindowRight() -> String {
        guard let screen = NSScreen.main else { return "No screen found." }
        let frame = screen.visibleFrame
        let rect = CGRect(x: frame.origin.x + frame.width / 2, y: frame.origin.y, width: frame.width / 2, height: frame.height)
        return setFocusedWindowFrame(rect)
    }

    /// Maximize the focused window.
    static func maximizeWindow() -> String {
        guard let screen = NSScreen.main else { return "No screen found." }
        return setFocusedWindowFrame(screen.visibleFrame)
    }

    /// Center the focused window on screen.
    static func centerWindow() -> String {
        guard let screen = NSScreen.main else { return "No screen found." }
        guard let frame = getFocusedWindowFrame() else { return "No focused window found." }
        let visFrame = screen.visibleFrame
        let x = visFrame.origin.x + (visFrame.width - frame.width) / 2
        let y = visFrame.origin.y + (visFrame.height - frame.height) / 2
        return setFocusedWindowFrame(CGRect(x: x, y: y, width: frame.width, height: frame.height))
    }
}
