import AppKit

class ChatPopover {
    weak var controller: PetController?

    var window: NSWindow?
    var scrollView: NSScrollView!
    var chatTextView: NSTextView!
    var inputField: NSTextField!
    var micButton: NSButton!
    var stopSpeakButton: NSButton!
    var providerButton: NSButton!
    var isVisible = false

    private var clickOutsideMonitor: Any?
    private var escapeMonitor: Any?
    private var isWaitingForAI = false

    let popoverWidth: CGFloat = 420
    let popoverHeight: CGFloat = 420

    /// Whether to speak responses aloud
    var speakResponses = true

    /// Reference to the AI service
    let ai = AIService.shared

    // MARK: - Show / Hide

    func toggle(relativeTo petFrame: CGRect) {
        if isVisible {
            hide()
        } else {
            show(relativeTo: petFrame)
        }
    }

    func show(relativeTo petFrame: CGRect) {
        if window == nil {
            createWindow()
        }

        // Position above the pet
        guard let screen = NSScreen.main else { return }
        var x = petFrame.midX - popoverWidth / 2
        let y = petFrame.maxY + 8

        // Clamp to screen
        x = max(screen.frame.minX + 4, min(x, screen.frame.maxX - popoverWidth - 4))
        let clampedY = min(y, screen.frame.maxY - popoverHeight - 4)

        window?.setFrameOrigin(NSPoint(x: x, y: clampedY))
        window?.orderFrontRegardless()
        window?.makeKey()
        window?.makeFirstResponder(inputField)

        isVisible = true

        // Show welcome if empty
        if chatTextView.string.isEmpty {
            let providerStatus = ai.isConfigured ? "✅ \(ai.activeProvider.displayName)" : "⚠️ No AI configured"
            appendMessage(from: "pet", text: "hey sir! i'm joni 🐱\n\nusing \(providerStatus)\n\n💡 recommended: Gemini (FREE & smart)\n1. get key: aistudio.google.com/apikey\n2. type: set gemini key YOUR_KEY\n3. type: use gemini\n\n🎤 say \"oye\" to wake me, \"bye\" to sleep\n\nother options:\n• ollama (local): \"use ollama\"\n• claude/openai (paid)\n\ntry: ask me anything, \"read news\", \"open Safari\" 🎤")
        }

        setupDismissMonitors()
    }

    func hide() {
        window?.orderOut(nil)
        isVisible = false
        removeDismissMonitors()
        // Only resume walking if not sleeping
        if controller?.pet.state != .sleeping {
            controller?.pet.state = .walking
        }
    }

    func updatePosition(relativeTo petFrame: CGRect) {
        guard let win = window, isVisible else { return }
        guard let screen = NSScreen.main else { return }
        var x = petFrame.midX - popoverWidth / 2
        let y = petFrame.maxY + 8
        x = max(screen.frame.minX + 4, min(x, screen.frame.maxX - popoverWidth - 4))
        let clampedY = min(y, screen.frame.maxY - popoverHeight - 4)
        win.setFrameOrigin(NSPoint(x: x, y: clampedY))
    }

    // MARK: - Window Creation

    func createWindow() {
        let win = KeyablePanel(
            contentRect: CGRect(x: 0, y: 0, width: popoverWidth, height: popoverHeight),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        win.isOpaque = false
        win.backgroundColor = .clear
        win.hasShadow = true
        win.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 10)
        win.collectionBehavior = [.moveToActiveSpace, .stationary]
        win.isFloatingPanel = true

        let container = NSView(frame: NSRect(x: 0, y: 0, width: popoverWidth, height: popoverHeight))
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor(white: 0.98, alpha: 1.0).cgColor
        container.layer?.cornerRadius = 14
        container.layer?.borderWidth = 1
        container.layer?.borderColor = NSColor(white: 0.88, alpha: 1.0).cgColor
        container.layer?.masksToBounds = true

        // Title bar
        let titleBar = NSView(frame: NSRect(x: 0, y: popoverHeight - 32, width: popoverWidth, height: 32))
        titleBar.wantsLayer = true
        titleBar.layer?.backgroundColor = NSColor(white: 0.95, alpha: 1.0).cgColor

        let titleLabel = NSTextField(labelWithString: "🐱 Joni — ask me anything!")
        titleLabel.font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        titleLabel.textColor = NSColor(white: 0.3, alpha: 1.0)
        titleLabel.frame = NSRect(x: 12, y: 6, width: popoverWidth - 100, height: 20)
        titleBar.addSubview(titleLabel)

        // Provider indicator
        providerButton = NSButton(frame: NSRect(x: popoverWidth - 82, y: 4, width: 74, height: 24))
        providerButton.bezelStyle = .inline
        providerButton.font = NSFont.systemFont(ofSize: 10, weight: .medium)
        providerButton.target = self
        providerButton.action = #selector(cycleProvider)
        updateProviderButton()
        titleBar.addSubview(providerButton)

        container.addSubview(titleBar)

        // Separator
        let sep = NSView(frame: NSRect(x: 0, y: popoverHeight - 33, width: popoverWidth, height: 1))
        sep.wantsLayer = true
        sep.layer?.backgroundColor = NSColor(white: 0.88, alpha: 1.0).cgColor
        container.addSubview(sep)

        // Chat scroll area
        let chatAreaHeight = popoverHeight - 33 - 40
        scrollView = NSScrollView(frame: NSRect(x: 0, y: 40, width: popoverWidth, height: chatAreaHeight))
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        chatTextView = NSTextView(frame: NSRect(x: 0, y: 0, width: popoverWidth - 16, height: chatAreaHeight))
        chatTextView.isEditable = false
        chatTextView.isSelectable = true
        chatTextView.drawsBackground = false
        chatTextView.textContainerInset = NSSize(width: 8, height: 8)
        chatTextView.font = NSFont.systemFont(ofSize: 12)
        chatTextView.textColor = NSColor(white: 0.2, alpha: 1.0)
        chatTextView.isRichText = true

        scrollView.documentView = chatTextView
        container.addSubview(scrollView)

        // Input bar
        let inputBar = NSView(frame: NSRect(x: 0, y: 0, width: popoverWidth, height: 40))
        inputBar.wantsLayer = true
        inputBar.layer?.backgroundColor = NSColor(white: 0.96, alpha: 1.0).cgColor

        let inputSep = NSView(frame: NSRect(x: 0, y: 39, width: popoverWidth, height: 1))
        inputSep.wantsLayer = true
        inputSep.layer?.backgroundColor = NSColor(white: 0.88, alpha: 1.0).cgColor
        inputBar.addSubview(inputSep)

        // Stop speaking button
        stopSpeakButton = NSButton(frame: NSRect(x: popoverWidth - 68, y: 6, width: 28, height: 28))
        stopSpeakButton.bezelStyle = .circular
        stopSpeakButton.title = "⏹"
        stopSpeakButton.font = NSFont.systemFont(ofSize: 14)
        stopSpeakButton.target = self
        stopSpeakButton.action = #selector(stopSpeaking)
        stopSpeakButton.toolTip = "Stop speaking"
        stopSpeakButton.isHidden = true
        inputBar.addSubview(stopSpeakButton)

        // Mic button
        micButton = NSButton(frame: NSRect(x: popoverWidth - 38, y: 6, width: 28, height: 28))
        micButton.bezelStyle = .circular
        micButton.title = "🎤"
        micButton.font = NSFont.systemFont(ofSize: 14)
        micButton.target = self
        micButton.action = #selector(toggleMic)
        micButton.toolTip = "Voice input (click to start/stop)"
        inputBar.addSubview(micButton)

        inputField = ChatInputField(frame: NSRect(x: 10, y: 6, width: popoverWidth - 86, height: 28))
        inputField.font = NSFont.systemFont(ofSize: 13)
        inputField.placeholderString = "Ask me something... (or tap 🎤)"
        inputField.isBordered = true
        inputField.bezelStyle = .roundedBezel
        inputField.focusRingType = .none
        inputField.target = self
        inputField.action = #selector(handleInput)
        inputBar.addSubview(inputField)
        container.addSubview(inputBar)

        win.contentView = container
        window = win
    }

    // MARK: - Voice

    @objc func toggleMic() {
        guard let voice = controller?.voiceController else { return }
        // Also stop speaking if it's talking
        if voice.isSpeaking {
            voice.stopSpeaking()
            stopSpeakButton?.isHidden = true
        }
        if voice.listenMode == .active && voice.isListening {
            voice.stopListening()
            appendMessage(from: "pet", text: "🔇 Stopped listening.")
        } else {
            voice.switchToActiveListening()
            appendMessage(from: "pet", text: "🎤 Listening... speak now!")
            controller?.showBubble(text: "listening... 🎤")
        }
        updateMicButton()
    }

    @objc func stopSpeaking() {
        controller?.voiceController.stopSpeaking()
        stopSpeakButton?.isHidden = true
    }

    func updateMicButton() {
        guard let voice = controller?.voiceController else { return }
        if voice.isListening {
            micButton?.title = "🔴"
            micButton?.toolTip = "Listening... (click to stop)"
        } else {
            micButton?.title = "🎤"
            micButton?.toolTip = "Voice input (click to start)"
        }
    }

    @objc func cycleProvider() {
        let providers = AIService.Provider.allCases
        if let idx = providers.firstIndex(of: ai.activeProvider) {
            let nextIdx = (providers.index(after: idx)) % providers.count
            ai.activeProvider = providers[nextIdx]
            ai.saveKeys()
            updateProviderButton()
            let status = ai.isConfigured ? "ready ✅" : "needs API key ⚠️"
            appendMessage(from: "pet", text: "Switched to \(ai.activeProvider.displayName) — \(status)")
        }
    }

    func updateProviderButton() {
        let icon = ai.isConfigured ? "🟢" : "🔴"
        let name: String
        switch ai.activeProvider {
        case .ollama: name = "Ollama"
        case .gemini: name = "Gemini"
        case .claude: name = "Claude"
        case .openai: name = "OpenAI"
        }
        providerButton?.title = "\(icon) \(name)"
        providerButton?.toolTip = "\(ai.activeProvider.displayName) — click to switch"
    }

    // MARK: - Chat Logic

    @objc func handleInput() {
        let text = inputField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        inputField.stringValue = ""

        // Stop speaking immediately if pet is talking (interrupt)
        controller?.voiceController.stopSpeaking()
        stopSpeakButton?.isHidden = true

        appendMessage(from: "you", text: text)
        processCommand(text)
    }

    /// Called by voice controller when speech is recognized
    func handleVoiceInput(_ text: String) {
        DispatchQueue.main.async { [weak self] in
            // Stop speaking immediately (user interrupted)
            self?.controller?.voiceController.stopSpeaking()
            self?.stopSpeakButton?.isHidden = true

            self?.appendMessage(from: "you", text: "🎤 \(text)")
            self?.processCommand(text)
        }
    }

    func processCommand(_ input: String) {
        let lowered = input.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)

        // ── "bye" → sleep ──
        if lowered == "bye" || lowered == "bye bye" || lowered == "bye joni" || lowered == "goodbye" || lowered == "good night" || lowered == "goodnight" {
            controller?.goToSleep()
            return
        }

        // ── API Key Configuration ──

        if lowered.hasPrefix("set claude key ") || lowered.hasPrefix("set anthropic key ") {
            let key: String
            if lowered.hasPrefix("set claude key ") {
                key = String(input.dropFirst(15)).trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                key = String(input.dropFirst(18)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            ai.claudeAPIKey = key
            ai.activeProvider = .claude
            ai.saveKeys()
            updateProviderButton()
            respondWith("✅ Claude API key saved! I'm now powered by Claude 🧠")
            return
        }

        if lowered.hasPrefix("set openai key ") {
            let key = String(input.dropFirst(15)).trimmingCharacters(in: .whitespacesAndNewlines)
            ai.openAIAPIKey = key
            ai.activeProvider = .openai
            ai.saveKeys()
            updateProviderButton()
            respondWith("✅ OpenAI API key saved! I'm now powered by OpenAI 🧠")
            return
        }

        if lowered.hasPrefix("set gemini key ") || lowered.hasPrefix("set google key ") {
            let key = String(input.dropFirst(15)).trimmingCharacters(in: .whitespacesAndNewlines)
            ai.geminiAPIKey = key
            ai.activeProvider = .gemini
            ai.saveKeys()
            updateProviderButton()
            respondWith("✅ Gemini key saved! Free AI is ready 🧠✨\nGemini gives you 15 requests/min for free!")
            return
        }

        if lowered.hasPrefix("set ollama model ") || (lowered.hasPrefix("set model ") && ai.activeProvider == .ollama) {
            let model = lowered.hasPrefix("set ollama model ")
                ? String(input.dropFirst(17)).trimmingCharacters(in: .whitespacesAndNewlines)
                : String(input.dropFirst(10)).trimmingCharacters(in: .whitespacesAndNewlines)
            ai.ollamaModel = model
            ai.saveKeys()
            respondWith("✅ Ollama model set to \(model)\nMake sure it's pulled: ollama pull \(model)")
            return
        }

        if lowered.hasPrefix("set ollama url ") {
            let url = String(input.dropFirst(15)).trimmingCharacters(in: .whitespacesAndNewlines)
            ai.ollamaURL = url
            ai.saveKeys()
            respondWith("✅ Ollama URL set to \(url)")
            return
        }

        if lowered == "set key" || lowered == "api key" || lowered == "configure" || lowered == "setup" {
            respondWith("""
            🔑 AI Provider Setup:

            🟢 FREE — Ollama (Local, no key needed):
            • "use ollama" — just needs Ollama installed
            • brew install ollama && ollama serve && ollama pull llama3.2

            🟢 FREE — Gemini (Google, free tier):
            • "set gemini key <key>"
            • Get free key: aistudio.google.com/apikey
            • 15 requests/min, 1M tokens/day!

            💳 Paid — Claude:
            • "set claude key sk-ant-..."

            💳 Paid — OpenAI:
            • "set openai key sk-..."

            Current: \(ai.activeProvider.displayName) \(ai.isConfigured ? "✅" : "⚠️")
            Switch: "use ollama", "use gemini", "use claude", "use openai"
            """)
            return
        }

        if lowered == "use ollama" || lowered == "switch to ollama" {
            ai.activeProvider = .ollama
            ai.saveKeys()
            updateProviderButton()
            ai.checkOllamaStatus { [weak self] running, message in
                if running {
                    self?.respondWith("🟢 Switched to Ollama (free & local)!\n\(message)")
                } else {
                    self?.respondWith("⚠️ Ollama selected but: \(message)\n\nSetup:\n1. brew install ollama\n2. ollama serve\n3. ollama pull llama3.2")
                }
            }
            return
        }

        if lowered == "use gemini" || lowered == "switch to gemini" || lowered == "use google" {
            ai.activeProvider = .gemini
            ai.saveKeys()
            updateProviderButton()
            respondWith("Switched to Gemini! \(ai.isConfigured ? "✅ Ready (free tier)" : "⚠️ Need key: set gemini key <key>\nGet free key: aistudio.google.com/apikey")")
            return
        }

        if lowered == "use claude" || lowered == "switch to claude" {
            ai.activeProvider = .claude
            ai.saveKeys()
            updateProviderButton()
            respondWith("Switched to Claude! \(ai.isConfigured ? "✅ Ready" : "⚠️ Need key: set claude key <key>")")
            return
        }

        if lowered == "use openai" || lowered == "switch to openai" || lowered == "use gpt" {
            ai.activeProvider = .openai
            ai.saveKeys()
            updateProviderButton()
            respondWith("Switched to OpenAI! \(ai.isConfigured ? "✅ Ready" : "⚠️ Need key: set openai key <key>")")
            return
        }

        if lowered.hasPrefix("set model ") {
            let model = String(input.dropFirst(10)).trimmingCharacters(in: .whitespacesAndNewlines)
            switch ai.activeProvider {
            case .ollama: ai.ollamaModel = model
            case .gemini: ai.geminiModel = model
            case .claude: ai.claudeModel = model
            case .openai: ai.openAIModel = model
            }
            ai.saveKeys()
            respondWith("✅ Model set to \(model) for \(ai.activeProvider.displayName)")
            return
        }

        // ── Screen reading with AI analysis ──

        if lowered.contains("what's on my screen") || lowered.contains("whats on my screen") || lowered.contains("describe screen") || lowered == "screen" || lowered.contains("analyze screen") || lowered.contains("analyse screen") {
            appendMessage(from: "pet", text: "Let me look... 👀")
            controller?.showBubble(text: "looking... 👀")
            ScreenReader.summarizeScreen { [weak self] summary in
                if self?.ai.isConfigured == true {
                    // Use AI to give a smarter analysis
                    self?.ai.chat(message: input, screenContext: summary) { response, actions in
                        self?.respondWith(response)
                        self?.executeActions(actions)
                    }
                } else {
                    self?.respondWith(summary)
                }
            }
            return
        }

        if lowered.contains("read") && (lowered.contains("screen") || lowered.contains("text")) {
            appendMessage(from: "pet", text: "Reading your screen... 🔍")
            controller?.showBubble(text: "reading... 🔍")
            ScreenReader.readScreenText { [weak self] text in
                DispatchQueue.main.async {
                    let trimmed = String(text.prefix(2000))
                    if self?.ai.isConfigured == true {
                        self?.ai.chat(message: input, screenContext: trimmed) { response, actions in
                            self?.respondWith(response)
                            self?.executeActions(actions)
                        }
                    } else {
                        self?.respondWith("📝 Here's what I can read:\n\n\(String(trimmed.prefix(1000)))")
                    }
                }
            }
            return
        }

        // Screen interaction: click on text
        if lowered.hasPrefix("click on ") || lowered.hasPrefix("click ") || lowered.hasPrefix("tap on ") || lowered.hasPrefix("tap ") {
            var target = input
            for prefix in ["click on ", "click ", "tap on ", "tap "] {
                if lowered.hasPrefix(prefix) {
                    target = String(input.dropFirst(prefix.count))
                    break
                }
            }
            target = target.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            appendMessage(from: "pet", text: "Looking for \"\(target)\" on screen... �")
            controller?.showBubble(text: "clicking... 🖱️")
            ScreenInteractor.findAndClick(text: target) { [weak self] result in
                self?.respondWith(result)
            }
            return
        }

        // Find text on screen
        if lowered.hasPrefix("find on screen ") || lowered.hasPrefix("locate ") || lowered.hasPrefix("where is ") {
            var target = input
            for prefix in ["find on screen ", "locate ", "where is "] {
                if lowered.hasPrefix(prefix) {
                    target = String(input.dropFirst(prefix.count))
                    break
                }
            }
            target = target.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "\"'?"))
            appendMessage(from: "pet", text: "Searching for \"\(target)\"... 🔍")
            ScreenInteractor.findTextPositions(text: target) { [weak self] positions in
                if positions.isEmpty {
                    self?.respondWith("Couldn't find \"\(target)\" on screen. 😿")
                } else {
                    let list = positions.prefix(5).map { "• \"\($0.text)\" at (\(Int($0.x)), \(Int($0.y)))" }.joined(separator: "\n")
                    self?.respondWith("Found \"\(target)\" in \(positions.count) location(s):\n\(list)")
                }
            }
            return
        }

        // Type text
        if lowered.hasPrefix("type ") || lowered.hasPrefix("write ") || lowered.hasPrefix("input ") {
            var text = input
            for prefix in ["type ", "write ", "input "] {
                if lowered.hasPrefix(prefix) {
                    text = String(input.dropFirst(prefix.count))
                    break
                }
            }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            appendMessage(from: "pet", text: "Typing... ⌨️")
            controller?.showBubble(text: "typing... ⌨️")
            DispatchQueue.global(qos: .userInitiated).async {
                ScreenInteractor.typeText(text)
                DispatchQueue.main.async { [weak self] in
                    self?.respondWith("Typed: \"\(text)\" ✅")
                }
            }
            return
        }

        // Keyboard shortcuts
        if lowered == "copy" || lowered == "press copy" || lowered.contains("cmd c") || lowered.contains("command c") {
            ScreenInteractor.pressCopy()
            respondWith("Copied! (⌘C) ✅")
            return
        }
        if lowered == "paste" || lowered == "press paste" || lowered.contains("cmd v") || lowered.contains("command v") {
            ScreenInteractor.pressPaste()
            respondWith("Pasted! (⌘V) ✅")
            return
        }
        if lowered == "undo" || lowered == "press undo" || lowered.contains("cmd z") || lowered.contains("command z") {
            ScreenInteractor.pressUndo()
            respondWith("Undone! (⌘Z) ✅")
            return
        }
        if lowered == "select all" || lowered.contains("cmd a") || lowered.contains("command a") {
            ScreenInteractor.pressSelectAll()
            respondWith("Selected all! (⌘A) ✅")
            return
        }
        if lowered == "enter" || lowered == "press enter" || lowered == "return" {
            ScreenInteractor.pressEnter()
            respondWith("Pressed Enter ✅")
            return
        }
        if lowered == "escape" || lowered == "press escape" {
            ScreenInteractor.pressEscape()
            respondWith("Pressed Escape ✅")
            return
        }
        if lowered == "tab" || lowered == "press tab" {
            ScreenInteractor.pressTab()
            respondWith("Pressed Tab ✅")
            return
        }

        // Scroll commands
        if lowered.contains("scroll down") {
            let lines: Int32 = lowered.contains("lot") || lowered.contains("more") ? 10 : 3
            ScreenInteractor.scrollDown(lines: lines)
            respondWith("Scrolled down ⬇️")
            return
        }
        if lowered.contains("scroll up") {
            let lines: Int32 = lowered.contains("lot") || lowered.contains("more") ? 10 : 3
            ScreenInteractor.scrollUp(lines: lines)
            respondWith("Scrolled up ⬆️")
            return
        }

        // Window management
        if lowered.contains("tile left") || lowered.contains("snap left") || lowered.contains("window left") {
            let result = ScreenInteractor.tileWindowLeft()
            respondWith("Tiled window left ◀️ \(result)")
            return
        }
        if lowered.contains("tile right") || lowered.contains("snap right") || lowered.contains("window right") {
            let result = ScreenInteractor.tileWindowRight()
            respondWith("Tiled window right ▶️ \(result)")
            return
        }
        if lowered.contains("maximize") || lowered.contains("full screen") || lowered.contains("make big") {
            let result = ScreenInteractor.maximizeWindow()
            respondWith("Maximized window 🔲 \(result)")
            return
        }
        if lowered.contains("center window") || lowered.contains("center the window") {
            let result = ScreenInteractor.centerWindow()
            respondWith("Centered window 🎯 \(result)")
            return
        }

        // Click at coordinates: "click at 100,200"
        if lowered.hasPrefix("click at ") {
            let coords = String(input.dropFirst(9)).trimmingCharacters(in: .whitespaces)
            let parts = coords.components(separatedBy: CharacterSet(charactersIn: ", ")).filter { !$0.isEmpty }
            if parts.count >= 2, let x = Double(parts[0]), let y = Double(parts[1]) {
                ScreenInteractor.click(at: CGPoint(x: x, y: y))
                respondWith("Clicked at (\(Int(x)), \(Int(y))) ✅")
            } else {
                respondWith("Please specify coordinates like: click at 100, 200")
            }
            return
        }

        // Double click
        if lowered.hasPrefix("double click on ") || lowered.hasPrefix("double click ") {
            var target = input
            for prefix in ["double click on ", "double click "] {
                if lowered.hasPrefix(prefix) {
                    target = String(input.dropFirst(prefix.count))
                    break
                }
            }
            target = target.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            appendMessage(from: "pet", text: "Double-clicking \"\(target)\"... 🖱️🖱️")
            ScreenInteractor.findTextPositions(text: target) { [weak self] positions in
                if let first = positions.first {
                    ScreenInteractor.doubleClick(at: CGPoint(x: first.x, y: first.y))
                    self?.respondWith("Double-clicked on \"\(target)\" ✅")
                } else {
                    self?.respondWith("Couldn't find \"\(target)\" on screen.")
                }
            }
            return
        }

        // Right click
        if lowered.hasPrefix("right click on ") || lowered.hasPrefix("right click ") {
            var target = input
            for prefix in ["right click on ", "right click "] {
                if lowered.hasPrefix(prefix) {
                    target = String(input.dropFirst(prefix.count))
                    break
                }
            }
            target = target.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            appendMessage(from: "pet", text: "Right-clicking \"\(target)\"... 🖱️")
            ScreenInteractor.findTextPositions(text: target) { [weak self] positions in
                if let first = positions.first {
                    ScreenInteractor.rightClick(at: CGPoint(x: first.x, y: first.y))
                    self?.respondWith("Right-clicked on \"\(target)\" ✅")
                } else {
                    self?.respondWith("Couldn't find \"\(target)\" on screen.")
                }
            }
            return
        }

        // Voice control
        if lowered == "listen" || lowered == "start listening" || lowered == "voice" || lowered == "mic on" {
            controller?.voiceController.startListening()
            updateMicButton()
            respondWith("🎤 Listening... speak your command!")
            return
        }
        if lowered == "stop listening" || lowered == "mic off" || lowered == "stop" || lowered == "mute" {
            controller?.voiceController.stopListening()
            updateMicButton()
            respondWith("🔇 Stopped listening.")
            return
        }
        if lowered == "speak on" || lowered == "voice on" || lowered.contains("speak responses") {
            speakResponses = true
            respondWith("🔊 I'll speak my responses now!")
            return
        }
        if lowered == "speak off" || lowered == "voice off" || lowered == "quiet" || lowered == "shh" || lowered == "silent" {
            speakResponses = false
            controller?.voiceController.stopSpeaking()
            respondWith("🔇 I'll be quiet now.")
            return
        }

        // ── URL & Website commands ──

        // "google <query>" — direct Google search
        if lowered.hasPrefix("google ") {
            let query = String(input.dropFirst(7)).trimmingCharacters(in: .whitespaces)
            let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
            if let url = URL(string: "https://www.google.com/search?q=\(encoded)") {
                NSWorkspace.shared.open(url)
                respondWith("🔍 Googling \"\(query)\" 🚀")
                controller?.showBubble(text: "googling! 🔍")
            }
            return
        }

        // Detect URLs anywhere in the input
        if let url = extractURL(from: input) {
            openURL(url)
            return
        }

        // "go to youtube", "go to google", "browse twitter" etc. — detect website names
        if lowered.hasPrefix("go to ") || lowered.hasPrefix("browse ") || lowered.hasPrefix("visit ") || lowered.hasPrefix("navigate to ") {
            let prefix = lowered.hasPrefix("go to") ? 6 : lowered.hasPrefix("browse") ? 7 : lowered.hasPrefix("visit") ? 6 : 12
            let target = String(input.dropFirst(prefix)).trimmingCharacters(in: .whitespaces)
            let targetLower = target.lowercased()

            // Detect "go to google and search X" / "go to youtube and search X"
            let searchPatterns = [" and search ", " and search for ", " and look for ", " and find ", " search ", " to search "]
            for pattern in searchPatterns {
                if let range = targetLower.range(of: pattern) {
                    let site = String(targetLower[targetLower.startIndex..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
                    let query = String(target[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                    let encodedQuery = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query

                    // Route to the right search engine
                    var searchURL: URL?
                    if site.contains("youtube") || site.contains("yt") {
                        searchURL = URL(string: "https://www.youtube.com/results?search_query=\(encodedQuery)")
                    } else if site.contains("amazon") {
                        searchURL = URL(string: "https://www.amazon.com/s?k=\(encodedQuery)")
                    } else if site.contains("google") {
                        searchURL = URL(string: "https://www.google.com/search?q=\(encodedQuery)")
                    } else if site.contains("wikipedia") || site.contains("wiki") {
                        searchURL = URL(string: "https://en.wikipedia.org/w/index.php?search=\(encodedQuery)")
                    } else if site.contains("github") {
                        searchURL = URL(string: "https://github.com/search?q=\(encodedQuery)")
                    } else if site.contains("stackoverflow") || site.contains("stack overflow") {
                        searchURL = URL(string: "https://stackoverflow.com/search?q=\(encodedQuery)")
                    } else {
                        // Default: Google search
                        searchURL = URL(string: "https://www.google.com/search?q=\(encodedQuery)")
                    }

                    if let url = searchURL {
                        NSWorkspace.shared.open(url)
                        respondWith("🔍 Searching \(site) for \"\(query)\" 🚀")
                        controller?.showBubble(text: "searching! 🔍")
                        return
                    }
                }
            }

            // Check if it looks like a website/URL
            if let url = extractURL(from: target) {
                openURL(url)
                return
            }

            // Map common website names to URLs
            if let url = resolveWebsite(targetLower) {
                openURL(url)
                return
            }

            // Otherwise try as an app name
            let result = AppSearcher.switchToApp(named: target)
            respondWith(result)
            return
        }

        // App commands
        if lowered.hasPrefix("open ") {
            let target = String(input.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            let targetLower = target.lowercased()

            // Check if it's a URL
            if let url = extractURL(from: target) {
                openURL(url)
                return
            }

            // Check if it's a website name
            if let url = resolveWebsite(targetLower) {
                openURL(url)
                return
            }

            // Otherwise open as an app
            let result = AppSearcher.launchApp(named: target)
            respondWith(result)
            controller?.showBubble(text: "opening! 🚀")
            return
        }

        if lowered.hasPrefix("search ") || lowered.hasPrefix("find ") {
            let query = String(input.dropFirst(lowered.hasPrefix("search") ? 7 : 5)).trimmingCharacters(in: .whitespaces)
            let queryLower = query.lowercased()

            // Check if searching for apps specifically
            if queryLower.hasPrefix("app ") || queryLower.hasPrefix("apps ") || queryLower.hasPrefix("for app ") {
                let appQuery = query.replacingOccurrences(of: "^(app|apps|for app)\\s+", with: "", options: .regularExpression)
                let results = AppSearcher.searchApps(query: appQuery)
                if results.isEmpty {
                    respondWith("No apps found matching \"\(appQuery)\" 😿")
                } else {
                    let list = results.prefix(8).map { "• \($0.name)" }.joined(separator: "\n")
                    respondWith("Found these apps:\n\(list)\n\nSay \"open <name>\" to launch one!")
                }
                return
            }

            // "search on screen <text>" — find text on screen
            if queryLower.hasPrefix("on screen ") || queryLower.hasPrefix("screen for ") {
                let screenQuery = query.replacingOccurrences(of: "^(on screen|screen for)\\s+", with: "", options: .regularExpression)
                appendMessage(from: "pet", text: "Searching screen for \"\(screenQuery)\"... 🔍")
                ScreenInteractor.findTextPositions(text: screenQuery) { [weak self] positions in
                    if positions.isEmpty {
                        self?.respondWith("Couldn't find \"\(screenQuery)\" on screen 😿")
                    } else {
                        let list = positions.prefix(5).map { "• \"\($0.text)\" at (\(Int($0.x)), \(Int($0.y)))" }.joined(separator: "\n")
                        self?.respondWith("Found \"\(screenQuery)\":\n\(list)")
                    }
                }
                return
            }

            // Default: web search on Google
            let searchQuery = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
            if let url = URL(string: "https://www.google.com/search?q=\(searchQuery)") {
                NSWorkspace.shared.open(url)
                respondWith("🔍 Searching Google for \"\(query)\" 🚀")
                controller?.showBubble(text: "searching! 🔍")
            }
            return
        }

        if lowered.hasPrefix("switch to ") {
            let appName = String(input.dropFirst(10)).trimmingCharacters(in: .whitespaces)
            let result = AppSearcher.switchToApp(named: appName)
            respondWith(result)
            return
        }

        if lowered.contains("running") && lowered.contains("app") {
            let result = AppSearcher.listRunningApps()
            respondWith(result)
            return
        }

        // Help
        if lowered == "help" || lowered == "?" {
            respondWith("""
            Here's what I can do! 🐱🧠

            🧠 AI Brain (\(ai.activeProvider.displayName) \(ai.isConfigured ? "✅" : "⚠️")):
            • Ask me ANYTHING — I understand natural language!
            • I can write code, explain concepts, brainstorm
            • "what's on my screen?" — AI-powered screen analysis
            • "set claude key <key>" or "set openai key <key>"
            • "use claude" / "use openai" — switch provider
            • "set model <name>" — change model
            • "clear history" — reset AI conversation

            🎤 Voice:
            • Tap 🎤 button or say "listen"
            • "stop listening" / "mic off"
            • "speak on/off" — toggle spoken responses

            🖥️ Screen:
            • "what's on my screen?" — see open apps + AI analysis
            • "read my screen" — OCR visible text

            🖱️ Click & Interact:
            • "click on <text>" — find & click text on screen
            • "double click on <text>" / "right click on <text>"
            • "click at 100, 200" — click coordinates
            • "find on screen <text>" — locate text

            ⌨️ Keyboard:
            • "type hello world" — type text
            • "copy" / "paste" / "undo" / "select all"
            • "enter" / "escape" / "tab"

            📜 Scroll:
            • "scroll up/down"

            🪟 Windows:
            • "tile left/right" / "maximize" / "center window"

            📱 Apps:
            • "open Safari" / "search Slack" / "switch to Finder"
            • "running apps"

            💬 Chat:
            • "help" / "clear" / "clear history"
            """)
            return
        }

        if lowered == "clear" || lowered == "/clear" {
            chatTextView.string = ""
            respondWith("Chat cleared! ✨")
            return
        }

        if lowered == "clear history" || lowered == "reset" || lowered == "forget" {
            ai.clearHistory()
            chatTextView.string = ""
            respondWith("🧹 AI conversation history cleared! Fresh start ✨")
            return
        }

        // ── Direct watch/stream handler — works even if AI fails ──
        if let watchURL = directWatchHandler(lowered) {
            if let url = URL(string: watchURL.url) {
                NSWorkspace.shared.open(url)
                respondWith(watchURL.message)
            }
            return
        }

        // ── AI-powered fallback for everything else ──

        if ai.isConfigured {
            // Send to AI with optional screen context for smart queries
            isWaitingForAI = true
            appendMessage(from: "pet", text: "🤔 Thinking...")
            controller?.showBubble(text: "thinking... 🧠")

            // Check if the query might benefit from screen context
            let needsScreen = lowered.contains("screen") || lowered.contains("see") || lowered.contains("look") ||
                              lowered.contains("what") || lowered.contains("where") || lowered.contains("find") ||
                              lowered.contains("help me with") || lowered.contains("this") ||
                              lowered.contains("search") || lowered.contains("click") || lowered.contains("type") ||
                              lowered.contains("now") || lowered.contains("that") || lowered.contains("open") ||
                              lowered.contains("go to") || lowered.contains("close") || lowered.contains("press") ||
                              lowered.contains("scroll") || lowered.contains("read") || lowered.contains("show")

            let sendToAI = { [weak self] (context: String?) in
                self?.ai.chat(message: input, screenContext: context) { response, actions in
                    self?.isWaitingForAI = false
                    // Remove the "Thinking..." message
                    if let storage = self?.chatTextView.textStorage {
                        let fullText = storage.string
                        if let range = fullText.range(of: "\n\n🐱 Joni: 🤔 Thinking...", options: .backwards) {
                            let nsRange = NSRange(range, in: fullText)
                            storage.deleteCharacters(in: nsRange)
                        }
                    }
                    self?.respondWith(response)
                    self?.executeActions(actions)
                }
            }

            if needsScreen {
                ScreenReader.summarizeScreen { summary in
                    sendToAI(summary)
                }
            } else {
                sendToAI(nil)
            }
            return
        }

        // No AI configured — static fallbacks
        let fallbacks = [
            "Hmm, I need AI powers for that! 🧠 Say \"set claude key <key>\" or \"set openai key <key>\" to unlock my full potential!",
            "I'd love to help with that! Set up an API key first: \"set key\" for instructions 🔑",
            "That's beyond my basic commands — give me an AI brain! Say \"set key\" to configure 🐱🧠",
        ]
        respondWith(fallbacks.randomElement()!)
    }

    // MARK: - Execute AI Actions

    /// Execute actions returned by the AI (click, type, open apps, etc.)
    func executeActions(_ actions: [AIService.ParsedAction]) {
        // Check accessibility permission before screen interaction actions
        let needsAccessibility = actions.contains { ["click_text", "type_text", "press_enter", "press_search", "press_return", "press_copy", "press_paste", "press_undo", "press_escape", "press_tab", "select_all", "scroll_up", "scroll_down"].contains($0.type) }
        if needsAccessibility && !AXIsProcessTrusted() {
            appendMessage(from: "pet", text: "⚠️ need accessibility permission to interact with screen. go to System Settings → Privacy & Security → Accessibility → enable Joni")
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            }
            return
        }

        var delay = 0.5
        for action in actions {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                switch action.type {
                case "search_web":
                    let query = action.argument.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? action.argument
                    if let url = URL(string: "https://www.google.com/search?q=\(query)") {
                        NSWorkspace.shared.open(url)
                        self?.appendMessage(from: "pet", text: "🔍 searched \"\(action.argument)\" 🚀")
                    }
                case "click_text":
                    ScreenInteractor.findAndClick(text: action.argument) { result in
                        self?.appendMessage(from: "pet", text: result)
                    }
                case "type_text":
                    DispatchQueue.global(qos: .userInitiated).async {
                        ScreenInteractor.typeText(action.argument)
                    }
                case "open_app":
                    _ = AppSearcher.launchApp(named: action.argument)
                case "open_url":
                    if let url = URL(string: action.argument) {
                        NSWorkspace.shared.open(url)
                    } else if let url = URL(string: "https://\(action.argument)") {
                        NSWorkspace.shared.open(url)
                    }
                case "switch_app":
                    _ = AppSearcher.switchToApp(named: action.argument)
                case "scroll_down":
                    let lines = Int32(action.argument) ?? 3
                    ScreenInteractor.scrollDown(lines: lines)
                case "scroll_up":
                    let lines = Int32(action.argument) ?? 3
                    ScreenInteractor.scrollUp(lines: lines)
                case "press_copy":
                    ScreenInteractor.pressCopy()
                case "press_paste":
                    ScreenInteractor.pressPaste()
                case "press_undo":
                    ScreenInteractor.pressUndo()
                case "press_enter", "press_search", "press_return":
                    ScreenInteractor.pressEnter()
                case "press_escape":
                    ScreenInteractor.pressEscape()
                case "press_tab":
                    ScreenInteractor.pressTab()
                case "select_all":
                    ScreenInteractor.pressSelectAll()
                case "tile_left":
                    _ = ScreenInteractor.tileWindowLeft()
                case "tile_right":
                    _ = ScreenInteractor.tileWindowRight()
                case "maximize":
                    _ = ScreenInteractor.maximizeWindow()
                case "center_window":
                    _ = ScreenInteractor.centerWindow()
                default:
                    self?.appendMessage(from: "pet", text: "⚠️ unknown action: \(action.type)")
                }
            }
            // Stagger actions — clicks need more time for OCR, type needs time to finish
            switch action.type {
            case "click_text": delay += 2.0
            case "type_text": delay += 1.5
            case "open_app", "open_url", "switch_app": delay += 1.0
            default: delay += 0.5
            }
        }
    }

    /// Respond with text and optionally speak it
    func respondWith(_ text: String) {
        appendMessage(from: "pet", text: text)
        if speakResponses {
            controller?.voiceController.speak(text)
            stopSpeakButton?.isHidden = false
        }
    }

    // MARK: - Direct Watch/Stream Handler

    /// Handles common "watch X" requests directly without relying on AI output formatting.
    /// Returns (url, message) or nil if not a watch request.
    func directWatchHandler(_ input: String) -> (url: String, message: String)? {
        let lowered = input.lowercased()

        // Must contain a watch/stream trigger word
        let watchTriggers = ["watch", "wanna see", "wanna watch", "play", "stream", "put on", "show me"]
        guard watchTriggers.contains(where: { lowered.contains($0) }) else { return nil }

        // Live sports
        let sportsMap: [(keywords: [String], url: String, label: String)] = [
            (["ipl", "cricket", "t20", "odi", "test match", "bcci"],
             "https://www.jiocinema.com/sports/cricket", "ipl/cricket on jiocinema 🏏"),
            (["football", "soccer", "premier league", "la liga", "champions league", "fifa", "epl"],
             "https://www.jiocinema.com/sports/football", "football on jiocinema ⚽"),
            (["f1", "formula 1", "formula one", "grand prix"],
             "https://www.jiocinema.com/sports/formula-1", "F1 on jiocinema 🏎️"),
            (["nba", "basketball"],
             "https://www.jiocinema.com/sports/basketball", "basketball on jiocinema 🏀"),
            (["wwe", "wrestling"],
             "https://www.netflix.com/search?q=wwe", "WWE on netflix 🤼"),
        ]

        for sport in sportsMap {
            if sport.keywords.contains(where: { lowered.contains($0) }) {
                return (sport.url, "aight opening \(sport.label)")
            }
        }

        // Platform-specific: "watch X on netflix/youtube/etc"
        let platformMap: [(keywords: [String], urlTemplate: String, label: String)] = [
            (["on netflix", "netflix"],
             "https://www.netflix.com/search?q=QUERY", "netflix"),
            (["on prime", "prime video", "amazon prime"],
             "https://www.primevideo.com/search?phrase=QUERY", "prime video"),
            (["on hotstar", "hotstar", "disney+"],
             "https://www.hotstar.com/in/search/QUERY", "hotstar"),
            (["on youtube", "youtube", "yt"],
             "https://www.youtube.com/results?search_query=QUERY", "youtube"),
            (["on jiocinema", "jio cinema", "jiocinema"],
             "https://www.jiocinema.com/search/QUERY", "jiocinema"),
            (["on zee5", "zee5"],
             "https://www.zee5.com/search?q=QUERY", "zee5"),
            (["on sonyliv", "sony liv", "sonyliv"],
             "https://www.sonyliv.com/search/QUERY", "sonyliv"),
        ]

        // Extract what they want to watch (remove trigger words)
        var query = lowered
        for trigger in watchTriggers { query = query.replacingOccurrences(of: trigger, with: "") }
        for platform in platformMap {
            for kw in platform.keywords { query = query.replacingOccurrences(of: kw, with: "") }
        }
        query = query.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "  ", with: " ")

        // Check if user specified a platform
        for platform in platformMap {
            if platform.keywords.contains(where: { lowered.contains($0) }) {
                let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
                let url = platform.urlTemplate.replacingOccurrences(of: "QUERY", with: encoded)
                return (url, "bet, searching \"\(query)\" on \(platform.label) 🍿")
            }
        }

        // No platform specified — default to YouTube search for general content
        if !query.isEmpty {
            let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
            return ("https://www.youtube.com/results?search_query=\(encoded)",
                    "searching \"\(query)\" on youtube 🍿 want a different platform?")
        }

        return nil
    }

    // MARK: - Chat Display

    func appendMessage(from sender: String, text: String) {
        let storage = chatTextView.textStorage!

        if storage.length > 0 {
            storage.append(NSAttributedString(string: "\n\n"))
        }

        let senderPrefix: String
        let senderColor: NSColor
        if sender == "you" {
            senderPrefix = "You: "
            senderColor = NSColor.systemBlue
        } else {
            senderPrefix = "🐱 Joni: "
            senderColor = NSColor(red: 1.0, green: 0.55, blue: 0.2, alpha: 1.0)
        }

        let senderAttr = NSAttributedString(string: senderPrefix, attributes: [
            .font: NSFont.systemFont(ofSize: 12, weight: .bold),
            .foregroundColor: senderColor,
        ])

        let textAttr = NSAttributedString(string: text, attributes: [
            .font: NSFont.systemFont(ofSize: 12),
            .foregroundColor: NSColor(white: 0.2, alpha: 1.0),
        ])

        storage.append(senderAttr)
        storage.append(textAttr)

        // Scroll to bottom
        chatTextView.scrollToEndOfDocument(nil)
    }

    // MARK: - Dismiss monitors

    func setupDismissMonitors() {
        removeDismissMonitors()

        clickOutsideMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self = self, self.isVisible else { return }
            if let win = self.window, !NSPointInRect(NSEvent.mouseLocation, win.frame) {
                // Also check if click is on the pet
                if let petWin = self.controller?.petWindow, NSPointInRect(NSEvent.mouseLocation, petWin.frame) {
                    return // Let the pet handle it
                }
                self.hide()
            }
        }

        escapeMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Escape
                self?.hide()
                return nil
            }
            return event
        }
    }

    func removeDismissMonitors() {
        if let m = clickOutsideMonitor { NSEvent.removeMonitor(m); clickOutsideMonitor = nil }
        if let m = escapeMonitor { NSEvent.removeMonitor(m); escapeMonitor = nil }
    }

    // MARK: - URL & Website Helpers

    /// Extract a URL from text. Handles "www.x.com", "http://...", "x.com" etc.
    func extractURL(from text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)

        // Direct URL patterns
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            return URL(string: trimmed)
        }
        if trimmed.hasPrefix("www.") {
            return URL(string: "https://\(trimmed)")
        }

        // Check for domain-like patterns: word.tld or word.tld/path
        let domainPattern = #"^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?(\.[a-zA-Z]{2,})+(/\S*)?$"#
        if let _ = trimmed.range(of: domainPattern, options: .regularExpression) {
            return URL(string: "https://\(trimmed)")
        }

        // Also try to find a URL embedded in longer text
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        if let match = detector?.firstMatch(in: text, options: [], range: NSRange(text.startIndex..., in: text)) {
            return match.url
        }

        return nil
    }

    /// Map common website names to URLs
    func resolveWebsite(_ name: String) -> URL? {
        let websites: [String: String] = [
            "youtube": "https://www.youtube.com",
            "google": "https://www.google.com",
            "gmail": "https://mail.google.com",
            "twitter": "https://twitter.com",
            "x": "https://x.com",
            "facebook": "https://www.facebook.com",
            "instagram": "https://www.instagram.com",
            "reddit": "https://www.reddit.com",
            "github": "https://github.com",
            "stackoverflow": "https://stackoverflow.com",
            "stack overflow": "https://stackoverflow.com",
            "linkedin": "https://www.linkedin.com",
            "amazon": "https://www.amazon.com",
            "netflix": "https://www.netflix.com",
            "spotify": "https://open.spotify.com",
            "twitch": "https://www.twitch.tv",
            "discord": "https://discord.com",
            "whatsapp": "https://web.whatsapp.com",
            "telegram": "https://web.telegram.org",
            "wikipedia": "https://www.wikipedia.org",
            "chatgpt": "https://chat.openai.com",
            "maps": "https://maps.google.com",
            "drive": "https://drive.google.com",
            "docs": "https://docs.google.com",
            "sheets": "https://sheets.google.com",
            "slides": "https://slides.google.com",
            "notion": "https://www.notion.so",
            "figma": "https://www.figma.com",
            "canva": "https://www.canva.com",
            "pinterest": "https://www.pinterest.com",
            "tiktok": "https://www.tiktok.com",
            "yahoo": "https://www.yahoo.com",
            "bing": "https://www.bing.com",
            "apple": "https://www.apple.com",
        ]
        if let urlStr = websites[name] {
            return URL(string: urlStr)
        }
        return nil
    }

    /// Open a URL in the default browser
    func openURL(_ url: URL) {
        NSWorkspace.shared.open(url)
        let host = url.host ?? url.absoluteString
        respondWith("🌐 Opening \(host)! 🚀")
        controller?.showBubble(text: "browsing! 🌐")
    }
}

// MARK: - Keyable Panel (allows text input in floating window)

class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

// MARK: - Input field that forwards Enter key

class ChatInputField: NSTextField {
    override func textDidEndEditing(_ notification: Notification) {
        // Check if it was Enter key
        if let movement = notification.userInfo?["NSTextMovement"] as? Int, movement == NSReturnTextMovement {
            sendAction(action, to: target)
        }
        super.textDidEndEditing(notification)
    }
}
