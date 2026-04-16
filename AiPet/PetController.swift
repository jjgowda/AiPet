import AppKit

class PetController {
    var pet = PetState()
    var petWindow: NSWindow!
    var petView: PetView!
    var displayLink: CVDisplayLink?
    var bubbleWindow: NSWindow?
    var bubbleLabel: NSTextField?
    var chatPopover = ChatPopover()
    var voiceController = VoiceController()

    func start() {
        setupWindow()
        chatPopover.controller = self
        voiceController.chatPopover = chatPopover
        voiceController.petController = self

        // Normal voice command handler (active mode)
        voiceController.onVoiceCommand = { [weak self] text in
            self?.chatPopover.handleVoiceInput(text)
        }

        // Wake word "oye" handler
        voiceController.onWakeWord = { [weak self] in
            self?.wakeUp()
        }

        // Sleep word "bye" handler
        voiceController.onSleepWord = { [weak self] in
            self?.goToSleep()
        }

        startDisplayLink()
        scheduleBubbles()

        // Start in sleeping state with wake word listening
        pet.state = .sleeping
        voiceController.requestPermissions { [weak self] granted in
            if granted {
                self?.voiceController.startWakeWordListening()
                self?.showBubble(text: "zzz... say \"oye\" 🐱")
            }
        }
    }

    // MARK: - Wake / Sleep

    /// Called when "oye" wake word is detected
    func wakeUp() {
        guard pet.state == .sleeping else { return }

        pet.state = .idle
        pet.idleEndTime = CACurrentMediaTime() + 999999

        showBubble(text: "yes sir! 🐱")
        chatPopover.show(relativeTo: petWindow.frame)
        chatPopover.appendMessage(from: "pet", text: "yes sir! i'm awake 🐱✨ what can i do for you?")

        // Switch to full active voice listening
        voiceController.switchToActiveListening()
        chatPopover.updateMicButton()

        // Speak the greeting
        voiceController.speak("yes sir! i'm awake, what can i do for you?")
        chatPopover.stopSpeakButton?.isHidden = false
    }

    /// Called when "bye" is said or typed
    func goToSleep() {
        // Say goodbye
        let farewells = [
            "bye bye sir! say oye when you need me 😴",
            "going to sleep sir! just say oye to wake me 😴",
            "goodnight sir! i'll be right here on the dock 😴🐱",
        ]
        let farewell = farewells.randomElement()!

        showBubble(text: "bye sir! 😴")

        if chatPopover.isVisible {
            chatPopover.appendMessage(from: "pet", text: farewell)
        }

        // Speak before sleeping
        voiceController.speak(farewell)

        // Delay the actual sleep to let speech finish
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
            guard let self = self else { return }
            self.chatPopover.hide()
            self.pet.state = .sleeping
            self.petView.needsDisplay = true

            // Switch back to wake word listening
            self.voiceController.switchToWakeWordMode()
            self.chatPopover.updateMicButton()

            self.showBubble(text: "zzz... 😴")
        }
    }

    // MARK: - Window Setup

    func setupWindow() {
        let size = pet.size
        let screen = NSScreen.main!
        let dockTopY = screen.visibleFrame.origin.y
        let y = dockTopY - size * 0.15

        let (dockX, dockWidth) = getDockArea(screenWidth: screen.frame.width)
        pet.dockX = dockX
        pet.dockWidth = dockWidth
        pet.x = dockX + dockWidth / 2

        petWindow = NSWindow(
            contentRect: CGRect(x: pet.x, y: y, width: size, height: size),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        petWindow.isOpaque = false
        petWindow.backgroundColor = .clear
        petWindow.hasShadow = false
        petWindow.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        petWindow.ignoresMouseEvents = false
        petWindow.collectionBehavior = [.moveToActiveSpace, .stationary]

        petView = PetView(frame: CGRect(x: 0, y: 0, width: size, height: size))
        petView.pet = pet
        petView.controller = self
        petWindow.contentView = petView
        petWindow.orderFrontRegardless()
    }

    func updateWindowSize() {
        let size = pet.size
        petView.frame = CGRect(x: 0, y: 0, width: size, height: size)
        petWindow.setContentSize(NSSize(width: size, height: size))
    }

    // MARK: - Dock Geometry

    func getDockArea(screenWidth: CGFloat) -> (CGFloat, CGFloat) {
        let dockDefaults = UserDefaults(suiteName: "com.apple.dock")
        let tileSize = CGFloat(dockDefaults?.double(forKey: "tilesize") ?? 48)
        let slotWidth = tileSize * 1.25

        var persistentApps = dockDefaults?.array(forKey: "persistent-apps")?.count ?? 0
        var persistentOthers = dockDefaults?.array(forKey: "persistent-others")?.count ?? 0

        if persistentApps == 0 && persistentOthers == 0 {
            persistentApps = 8
            persistentOthers = 3
        }

        let showRecents = dockDefaults?.bool(forKey: "show-recents") ?? true
        let recentApps = showRecents ? (dockDefaults?.array(forKey: "recent-apps")?.count ?? 0) : 0
        let totalIcons = persistentApps + persistentOthers + recentApps

        var dividers = 0
        if persistentApps > 0 && (persistentOthers > 0 || recentApps > 0) { dividers += 1 }
        if persistentOthers > 0 && recentApps > 0 { dividers += 1 }
        if showRecents && recentApps > 0 { dividers += 1 }

        let dividerWidth: CGFloat = 12.0
        var dockWidth = slotWidth * CGFloat(totalIcons) + CGFloat(dividers) * dividerWidth
        dockWidth *= 1.15

        let dockX = (screenWidth - dockWidth) / 2.0
        return (dockX, dockWidth)
    }

    // MARK: - Display Link (60fps tick)

    func startDisplayLink() {
        CVDisplayLinkCreateWithActiveCGDisplays(&displayLink)
        guard let displayLink = displayLink else { return }

        let callback: CVDisplayLinkOutputCallback = { _, _, _, _, _, userInfo -> CVReturn in
            let controller = Unmanaged<PetController>.fromOpaque(userInfo!).takeUnretainedValue()
            DispatchQueue.main.async { controller.tick() }
            return kCVReturnSuccess
        }

        CVDisplayLinkSetOutputCallback(displayLink, callback,
                                       Unmanaged.passUnretained(self).toOpaque())
        CVDisplayLinkStart(displayLink)
    }

    // MARK: - Animation Tick

    func tick() {
        guard let screen = NSScreen.main else { return }

        let (dockX, dockWidth) = getDockArea(screenWidth: screen.frame.width)
        pet.dockX = dockX
        pet.dockWidth = dockWidth

        let size = pet.size
        let minX = dockX
        let maxX = dockX + dockWidth - size
        let now = CACurrentMediaTime()

        switch pet.state {
        case .walking:
            pet.x += pet.baseSpeed * pet.speedMultiplier * CGFloat(pet.direction)
            pet.animFrame += 1

            if pet.x >= maxX {
                pet.x = maxX
                pet.direction = -1
                maybeIdle()
            } else if pet.x <= minX {
                pet.x = minX
                pet.direction = 1
                maybeIdle()
            }

        case .idle:
            pet.animFrame += 1
            if now >= pet.idleEndTime {
                pet.state = .walking
                if Double.random(in: 0...1) < 0.3 {
                    pet.direction *= -1
                }
            }

        case .sitting:
            pet.animFrame += 1

        case .sleeping:
            // Pet stays still, slow breathing animation
            pet.animFrame += 1
        }

        let dockTopY = screen.visibleFrame.origin.y
        let y = dockTopY - size * 0.15
        petWindow.setFrameOrigin(NSPoint(x: pet.x, y: y))
        petView.needsDisplay = true

        updateBubblePosition()

        // Keep popover tracking pet
        if chatPopover.isVisible {
            chatPopover.updatePosition(relativeTo: petWindow.frame)
        }
    }

    func maybeIdle() {
        if Double.random(in: 0...1) < 0.35 {
            pet.state = .idle
            pet.idleEndTime = CACurrentMediaTime() + Double.random(in: 2.0...5.0)
        }
    }

    // MARK: - Thought Bubbles

    func scheduleBubbles() {
        Timer.scheduledTimer(withTimeInterval: 6.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            if Double.random(in: 0...1) < 0.25 {
                if self.pet.state == .sleeping {
                    let sleepBubbles = ["zzz...", "💤", "😴", "zzz~ 💤", "sleeping...", "*snore*"]
                    self.showBubble(text: sleepBubbles.randomElement()!)
                } else {
                    self.showBubble()
                }
            }
        }
    }

    func showBubble(text: String? = nil) {
        let thoughts = [
            "meow~", "purr...", "nya!", "fish?", "zzz...",
            "~♪", "❤️", "...", "!!", "hehe",
            "warm~", "play!", "yum!", "sleepy~", "*stretch*",
            "hmm...", "*purr*", "pet me!", "*yawn*", "hi!",
        ]
        let message = text ?? thoughts.randomElement()!

        if bubbleWindow == nil {
            createBubbleWindow()
        }

        bubbleLabel?.stringValue = message
        let textSize = (message as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 11, weight: .medium)])
        let bubbleW = max(textSize.width + 20, 50)
        let bubbleH: CGFloat = 24

        bubbleWindow?.setContentSize(NSSize(width: bubbleW, height: bubbleH))
        bubbleLabel?.frame = NSRect(x: 0, y: 2, width: bubbleW, height: bubbleH - 4)
        bubbleWindow?.contentView?.layer?.cornerRadius = 10

        updateBubblePosition()
        bubbleWindow?.alphaValue = 1.0
        bubbleWindow?.orderFrontRegardless()

        // Fade out after 2.5 seconds
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in
            NSAnimationContext.runAnimationGroup({ ctx in
                ctx.duration = 0.4
                self?.bubbleWindow?.animator().alphaValue = 0.0
            }, completionHandler: {
                self?.bubbleWindow?.orderOut(nil)
            })
        }
    }

    func createBubbleWindow() {
        let w: CGFloat = 70
        let h: CGFloat = 24

        let win = NSWindow(
            contentRect: CGRect(x: 0, y: 0, width: w, height: h),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        win.isOpaque = false
        win.backgroundColor = .clear
        win.hasShadow = true
        win.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 2)
        win.ignoresMouseEvents = true
        win.collectionBehavior = [.moveToActiveSpace, .stationary]

        let container = NSView(frame: NSRect(x: 0, y: 0, width: w, height: h))
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.white.cgColor
        container.layer?.cornerRadius = 10
        container.layer?.borderWidth = 1
        container.layer?.borderColor = NSColor(white: 0.85, alpha: 1.0).cgColor

        let label = NSTextField(labelWithString: "")
        label.font = NSFont.systemFont(ofSize: 11, weight: .medium)
        label.textColor = NSColor(white: 0.2, alpha: 1.0)
        label.alignment = .center
        label.frame = NSRect(x: 0, y: 2, width: w, height: h - 4)
        container.addSubview(label)

        win.contentView = container
        bubbleWindow = win
        bubbleLabel = label
    }

    func updateBubblePosition() {
        guard let bubble = bubbleWindow, bubble.isVisible || bubble.alphaValue > 0 else { return }
        let petFrame = petWindow.frame
        let bubbleSize = bubble.frame.size
        let x = petFrame.midX - bubbleSize.width / 2
        let y = petFrame.maxY + 2
        bubble.setFrameOrigin(NSPoint(x: x, y: y))
    }

    // MARK: - Click interaction

    func handleClick() {
        if pet.state == .sleeping {
            // Clicking while sleeping also wakes up
            wakeUp()
        } else if chatPopover.isVisible {
            chatPopover.hide()
        } else {
            // Stop walking and open chat
            pet.state = .idle
            pet.idleEndTime = CACurrentMediaTime() + 999999 // Stay idle while chat open
            showBubble(text: "hey! 👋")
            chatPopover.show(relativeTo: petWindow.frame)
        }
    }

    deinit {
        if let displayLink = displayLink {
            CVDisplayLinkStop(displayLink)
        }
        voiceController.stopWakeWordListening()
        voiceController.stopListening()
        voiceController.stopSpeaking()
    }
}
