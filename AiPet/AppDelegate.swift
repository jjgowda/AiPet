import AppKit
import ScreenCaptureKit
import Speech
import AVFoundation

class AppDelegate: NSObject, NSApplicationDelegate {
    var controller: PetController?
    var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        requestAllPermissions()
        controller = PetController()
        controller?.start()
        // setupMenuBar is called from main.swift after run loop starts
        // but also call here as a fallback
        if statusItem == nil {
            setupMenuBar()
        }
    }

    // MARK: - Permission Requests (all at startup, once)

    func requestAllPermissions() {
        // 1. Screen Recording — just attempt a capture, macOS will prompt once
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: true) { _, _ in }

        // 2. Microphone
        AVCaptureDevice.requestAccess(for: .audio) { _ in }

        // 3. Speech Recognition
        SFSpeechRecognizer.requestAuthorization { _ in }

        // 4. Accessibility (for clicking/typing) — check and guide user
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        let trusted = AXIsProcessTrustedWithOptions(options)
        if !trusted {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                let alert = NSAlert()
                alert.messageText = "Accessibility Permission Needed"
                alert.informativeText = "Joni needs Accessibility access to click and type on your screen.\n\nGo to: System Settings → Privacy & Security → Accessibility → Enable Joni"
                alert.alertStyle = .informational
                alert.addButton(withTitle: "Open Settings")
                alert.addButton(withTitle: "Later")
                if alert.runModal() == .alertFirstButtonReturn {
                    NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
                }
            }
        }
    }

    // MARK: - Menu Bar

    func setupMenuBar() {
        // Keep existing statusItem if just refreshing the menu
        if statusItem == nil {
            statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        }
        if let button = statusItem?.button {
            button.title = "🐱"
            button.image = nil
        }

        let menu = NSMenu()

        let titleItem = NSMenuItem(title: "🐱 Joni", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)
        menu.addItem(NSMenuItem.separator())

        // Pet type submenu
        let petItem = NSMenuItem(title: "Pet", action: nil, keyEquivalent: "")
        let petMenu = NSMenu()
        let pets: [(String, String)] = [("🐱 Cat", "cat"), ("🐶 Dog", "dog"), ("🐰 Bunny", "bunny")]
        for (i, (name, _)) in pets.enumerated() {
            let item = NSMenuItem(title: name, action: #selector(switchPet(_:)), keyEquivalent: "")
            item.tag = i
            item.target = self
            item.state = i == 0 ? .on : .off
            petMenu.addItem(item)
        }
        petItem.submenu = petMenu
        menu.addItem(petItem)

        // Speed submenu
        let speedItem = NSMenuItem(title: "Speed", action: nil, keyEquivalent: "")
        let speedMenu = NSMenu()
        let speeds: [(String, CGFloat)] = [("Slow", 0.5), ("Normal", 1.0), ("Fast", 2.0)]
        for (i, (name, _)) in speeds.enumerated() {
            let item = NSMenuItem(title: name, action: #selector(switchSpeed(_:)), keyEquivalent: "")
            item.tag = i
            item.target = self
            item.state = i == 1 ? .on : .off
            speedMenu.addItem(item)
        }
        speedItem.submenu = speedMenu
        menu.addItem(speedItem)

        // Size submenu
        let sizeItem = NSMenuItem(title: "Size", action: nil, keyEquivalent: "")
        let sizeMenu = NSMenu()
        let sizes: [(String, CGFloat)] = [("Small", 48), ("Medium", 64), ("Large", 80)]
        for (i, (name, _)) in sizes.enumerated() {
            let item = NSMenuItem(title: name, action: #selector(switchSize(_:)), keyEquivalent: "")
            item.tag = i
            item.target = self
            item.state = i == 1 ? .on : .off
            sizeMenu.addItem(item)
        }
        sizeItem.submenu = sizeMenu
        menu.addItem(sizeItem)

        menu.addItem(NSMenuItem.separator())

        // Voice control toggle
        let voiceItem = NSMenuItem(title: "🎤 Start Voice Control", action: #selector(toggleVoice(_:)), keyEquivalent: "v")
        voiceItem.target = self
        menu.addItem(voiceItem)

        // Speak responses toggle
        let speakItem = NSMenuItem(title: "🔊 Speak Responses", action: #selector(toggleSpeak(_:)), keyEquivalent: "")
        speakItem.target = self
        speakItem.state = .on
        menu.addItem(speakItem)

        menu.addItem(NSMenuItem.separator())

        // AI Provider submenu
        let aiItem = NSMenuItem(title: "🧠 AI Provider", action: nil, keyEquivalent: "")
        let aiMenu = NSMenu()

        // -- FREE providers --
        let freeHeader = NSMenuItem(title: "── Free ──", action: nil, keyEquivalent: "")
        freeHeader.isEnabled = false
        aiMenu.addItem(freeHeader)

        let ollamaItem = NSMenuItem(title: "🟢 Ollama (Local/Free)", action: #selector(switchToOllama), keyEquivalent: "")
        ollamaItem.target = self
        ollamaItem.state = AIService.shared.activeProvider == .ollama ? .on : .off
        aiMenu.addItem(ollamaItem)

        let geminiItem = NSMenuItem(title: "🟢 Gemini (Free Tier)", action: #selector(switchToGemini), keyEquivalent: "")
        geminiItem.target = self
        geminiItem.state = AIService.shared.activeProvider == .gemini ? .on : .off
        aiMenu.addItem(geminiItem)

        // -- Paid providers --
        let paidHeader = NSMenuItem(title: "── Paid ──", action: nil, keyEquivalent: "")
        paidHeader.isEnabled = false
        aiMenu.addItem(paidHeader)

        let claudeItem = NSMenuItem(title: "Claude (Anthropic)", action: #selector(switchToClaude), keyEquivalent: "")
        claudeItem.target = self
        claudeItem.state = AIService.shared.activeProvider == .claude ? .on : .off
        aiMenu.addItem(claudeItem)
        let openAIItem = NSMenuItem(title: "OpenAI (GPT)", action: #selector(switchToOpenAI), keyEquivalent: "")
        openAIItem.target = self
        openAIItem.state = AIService.shared.activeProvider == .openai ? .on : .off
        aiMenu.addItem(openAIItem)

        aiMenu.addItem(NSMenuItem.separator())

        // -- Key setup --
        let setGeminiKey = NSMenuItem(title: "Set Gemini API Key… (free)", action: #selector(promptGeminiKey), keyEquivalent: "")
        setGeminiKey.target = self
        aiMenu.addItem(setGeminiKey)
        let setClaudeKey = NSMenuItem(title: "Set Claude API Key…", action: #selector(promptClaudeKey), keyEquivalent: "")
        setClaudeKey.target = self
        aiMenu.addItem(setClaudeKey)
        let setOpenAIKey = NSMenuItem(title: "Set OpenAI API Key…", action: #selector(promptOpenAIKey), keyEquivalent: "")
        setOpenAIKey.target = self
        aiMenu.addItem(setOpenAIKey)

        aiMenu.addItem(NSMenuItem.separator())

        // -- Ollama check --
        let ollamaCheck = NSMenuItem(title: "Check Ollama Status…", action: #selector(checkOllamaStatus), keyEquivalent: "")
        ollamaCheck.target = self
        aiMenu.addItem(ollamaCheck)

        aiMenu.addItem(NSMenuItem.separator())

        let statusStr: String
        switch AIService.shared.activeProvider {
        case .ollama: statusStr = "✅ Ollama (no key needed)"
        case .gemini: statusStr = AIService.shared.geminiAPIKey.isEmpty ? "⚠️ Need Gemini key" : "✅ Gemini configured"
        case .claude: statusStr = AIService.shared.claudeAPIKey.isEmpty ? "⚠️ Need Claude key" : "✅ Claude configured"
        case .openai: statusStr = AIService.shared.openAIAPIKey.isEmpty ? "⚠️ Need OpenAI key" : "✅ OpenAI configured"
        }
        let statusItem2 = NSMenuItem(title: statusStr, action: nil, keyEquivalent: "")
        statusItem2.isEnabled = false
        aiMenu.addItem(statusItem2)
        aiItem.submenu = aiMenu
        menu.addItem(aiItem)

        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem?.menu = menu
    }

    // MARK: - Actions

    @objc func switchPet(_ sender: NSMenuItem) {
        let pets = ["cat", "dog", "bunny"]
        guard sender.tag < pets.count else { return }
        controller?.pet.petType = pets[sender.tag]
        if let menu = sender.menu {
            for item in menu.items { item.state = item.tag == sender.tag ? .on : .off }
        }
    }

    @objc func switchSpeed(_ sender: NSMenuItem) {
        let speeds: [CGFloat] = [0.5, 1.0, 2.0]
        guard sender.tag < speeds.count else { return }
        controller?.pet.speedMultiplier = speeds[sender.tag]
        if let menu = sender.menu {
            for item in menu.items { item.state = item.tag == sender.tag ? .on : .off }
        }
    }

    @objc func switchSize(_ sender: NSMenuItem) {
        let sizes: [CGFloat] = [48, 64, 80]
        guard sender.tag < sizes.count else { return }
        controller?.pet.size = sizes[sender.tag]
        controller?.updateWindowSize()
        if let menu = sender.menu {
            for item in menu.items { item.state = item.tag == sender.tag ? .on : .off }
        }
    }

    @objc func toggleVoice(_ sender: NSMenuItem) {
        guard let voice = controller?.voiceController else { return }
        voice.toggleListening()
        controller?.chatPopover.updateMicButton()
        if voice.isListening {
            sender.title = "🔴 Stop Voice Control"
            controller?.showBubble(text: "listening... 🎤")
            // Make sure chat popover is open to show voice results
            if !(controller?.chatPopover.isVisible ?? false) {
                controller?.pet.state = .idle
                controller?.pet.idleEndTime = CACurrentMediaTime() + 999999
                if let frame = controller?.petWindow.frame {
                    controller?.chatPopover.show(relativeTo: frame)
                }
            }
        } else {
            sender.title = "🎤 Start Voice Control"
        }
    }

    @objc func toggleSpeak(_ sender: NSMenuItem) {
        guard let popover = controller?.chatPopover else { return }
        popover.speakResponses.toggle()
        sender.state = popover.speakResponses ? .on : .off
        if !popover.speakResponses {
            controller?.voiceController.stopSpeaking()
        }
    }

    @objc func switchToOllama() {
        AIService.shared.activeProvider = .ollama
        AIService.shared.saveKeys()
        controller?.chatPopover.updateProviderButton()
        setupMenuBar()
        // Check if Ollama is running
        AIService.shared.checkOllamaStatus { running, message in
            if running {
                self.controller?.chatPopover.respondWith("🟢 Switched to Ollama (free & local)! \(message)")
                self.controller?.showBubble(text: "Ollama ready! 🧠")
            } else {
                self.controller?.chatPopover.respondWith("⚠️ Ollama selected but: \(message)\n\nSetup:\n1. brew install ollama\n2. ollama serve\n3. ollama pull llama3.2")
                self.controller?.showBubble(text: "Need Ollama setup")
            }
        }
    }

    @objc func switchToGemini() {
        AIService.shared.activeProvider = .gemini
        AIService.shared.saveKeys()
        controller?.chatPopover.updateProviderButton()
        setupMenuBar()
        if AIService.shared.geminiAPIKey.isEmpty {
            promptGeminiKey()
        }
    }

    @objc func switchToClaude() {
        AIService.shared.activeProvider = .claude
        AIService.shared.saveKeys()
        controller?.chatPopover.updateProviderButton()
        setupMenuBar()
    }

    @objc func switchToOpenAI() {
        AIService.shared.activeProvider = .openai
        AIService.shared.saveKeys()
        controller?.chatPopover.updateProviderButton()
        setupMenuBar()
    }

    @objc func promptGeminiKey() {
        promptForAPIKey(provider: "Google Gemini (FREE)", currentKey: AIService.shared.geminiAPIKey,
                        hint: "Get your FREE key at:\nhttps://aistudio.google.com/apikey\n\n15 requests/min, 1M tokens/day — totally free!") { key in
            AIService.shared.geminiAPIKey = key
            AIService.shared.activeProvider = .gemini
            AIService.shared.saveKeys()
            self.controller?.chatPopover.updateProviderButton()
            self.setupMenuBar()
            self.controller?.chatPopover.respondWith("✅ Gemini key saved! Free AI is ready 🧠✨")
            self.controller?.showBubble(text: "Gemini ready! 🧠")
        }
    }

    @objc func promptClaudeKey() {
        promptForAPIKey(provider: "Claude (Anthropic)", currentKey: AIService.shared.claudeAPIKey,
                        hint: "Get your key at: console.anthropic.com\n(Requires billing)") { key in
            AIService.shared.claudeAPIKey = key
            AIService.shared.activeProvider = .claude
            AIService.shared.saveKeys()
            self.controller?.chatPopover.updateProviderButton()
            self.setupMenuBar()
            self.controller?.chatPopover.respondWith("✅ Claude API key saved! I'm powered by Claude now 🧠")
            self.controller?.showBubble(text: "AI ready! 🧠")
        }
    }

    @objc func promptOpenAIKey() {
        promptForAPIKey(provider: "OpenAI", currentKey: AIService.shared.openAIAPIKey,
                        hint: "Get your key at: platform.openai.com/api-keys\n(Requires billing)") { key in
            AIService.shared.openAIAPIKey = key
            AIService.shared.activeProvider = .openai
            AIService.shared.saveKeys()
            self.controller?.chatPopover.updateProviderButton()
            self.setupMenuBar()
            self.controller?.chatPopover.respondWith("✅ OpenAI API key saved! I'm powered by OpenAI now 🧠")
            self.controller?.showBubble(text: "AI ready! 🧠")
        }
    }

    @objc func checkOllamaStatus() {
        AIService.shared.checkOllamaStatus { running, message in
            let alert = NSAlert()
            alert.alertStyle = running ? .informational : .warning
            alert.messageText = running ? "✅ Ollama is Running" : "⚠️ Ollama Not Available"
            alert.informativeText = message + (running ? "" : "\n\nSetup:\n1. brew install ollama\n2. ollama serve\n3. ollama pull llama3.2")
            alert.runModal()
        }
    }

    private func promptForAPIKey(provider: String, currentKey: String, hint: String = "", onSave: @escaping (String) -> Void) {
        // Temporarily switch to regular app so we get a proper menu bar with Edit menu
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)

        // Create a temporary Edit menu so ⌘V paste works in the dialog
        let editMenu = NSMenu(title: "Edit")
        let cutItem = NSMenuItem(title: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        let copyItem = NSMenuItem(title: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        let pasteItem = NSMenuItem(title: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        let selectAllItem = NSMenuItem(title: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenu.addItem(cutItem)
        editMenu.addItem(copyItem)
        editMenu.addItem(pasteItem)
        editMenu.addItem(selectAllItem)

        let editMenuItem = NSMenuItem()
        editMenuItem.submenu = editMenu

        let savedMainMenu = NSApp.mainMenu
        let tempMenu = NSMenu(title: "MainMenu")
        tempMenu.addItem(editMenuItem)
        NSApp.mainMenu = tempMenu

        // Build the alert
        let alert = NSAlert()
        alert.messageText = "Enter \(provider) API Key"
        alert.informativeText = "Paste your key below (⌘V works).\nIt will be stored locally on your Mac.\n\n\(hint.isEmpty ? "• Claude: console.anthropic.com\n• OpenAI: platform.openai.com/api-keys\n• Gemini: aistudio.google.com/apikey (FREE)" : hint)"
        alert.alertStyle = .informational
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Cancel")

        let inputField = NSTextField(frame: NSRect(x: 0, y: 0, width: 360, height: 24))
        inputField.placeholderString = "sk-..."
        inputField.font = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)
        inputField.usesSingleLineMode = true
        inputField.lineBreakMode = .byTruncatingTail
        if !currentKey.isEmpty {
            let masked = String(currentKey.prefix(8)) + "..." + String(currentKey.suffix(4))
            inputField.placeholderString = masked
        }
        alert.accessoryView = inputField
        alert.window.initialFirstResponder = inputField

        let response = alert.runModal()

        // Restore menu and activation policy
        NSApp.mainMenu = savedMainMenu
        NSApp.setActivationPolicy(.accessory)

        if response == .alertFirstButtonReturn {
            let key = inputField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if !key.isEmpty {
                onSave(key)
            }
        }
    }

    @objc func quitApp() {
        NSApp.terminate(nil)
    }
}
