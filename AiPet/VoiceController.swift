import AppKit
import Speech
import AVFoundation

/// Handles continuous voice recognition and text-to-speech for the AI Pet.
class VoiceController: NSObject, AVSpeechSynthesizerDelegate {

    weak var chatPopover: ChatPopover?
    weak var petController: PetController?

    // Speech recognition
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()

    // Text-to-speech
    private let synthesizer = AVSpeechSynthesizer()

    // State
    private(set) var isListening = false
    private var lastTranscription = ""
    private var silenceTimer: Timer?

    /// Whether we were listening before speaking started (to auto-resume after)
    private var wasListeningBeforeSpeaking = false
    /// Whether the synthesizer is currently speaking
    private(set) var isSpeaking = false

    // ── Wake Word System ──
    enum ListenMode {
        case wakeWord   // Always-on, only listens for "oye"
        case active     // Full listening, sends commands to chat
    }
    private(set) var listenMode: ListenMode = .wakeWord
    /// Whether wake-word background listening is running
    private(set) var isWakeWordListening = false
    /// Timer to auto-restart wake word listening (Apple limits to ~1 min)
    private var wakeWordRestartTimer: Timer?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    // Callback when voice produces final text
    var onVoiceCommand: ((String) -> Void)?
    // Callback when wake word "oye" is detected
    var onWakeWord: (() -> Void)?
    // Callback when "bye" is detected
    var onSleepWord: (() -> Void)?

    // MARK: - Authorization

    /// Request microphone and speech recognition permissions.
    func requestPermissions(completion: @escaping (Bool) -> Void) {
        var micGranted = false
        var speechGranted = false
        let group = DispatchGroup()

        // Microphone access
        group.enter()
        if #available(macOS 14.0, *) {
            AVAudioApplication.requestRecordPermission { granted in
                micGranted = granted
                group.leave()
            }
        } else {
            // On older macOS, microphone access is handled differently
            micGranted = true
            group.leave()
        }

        // Speech recognition
        group.enter()
        SFSpeechRecognizer.requestAuthorization { status in
            speechGranted = (status == .authorized)
            group.leave()
        }

        group.notify(queue: .main) {
            completion(micGranted && speechGranted)
        }
    }

    // MARK: - Wake Word (Always-On Background Listening)

    /// Start always-on wake word listening. Runs in background, only triggers on "oye".
    func startWakeWordListening() {
        guard !isWakeWordListening else { return }

        // Check authorization first
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
            requestPermissions { [weak self] granted in
                if granted { self?.startWakeWordListening() }
            }
            return
        }

        listenMode = .wakeWord
        startListeningInternal()
        isWakeWordListening = true

        // Apple limits recognition to ~1 min. Restart periodically.
        wakeWordRestartTimer?.invalidate()
        wakeWordRestartTimer = Timer.scheduledTimer(withTimeInterval: 50, repeats: true) { [weak self] _ in
            guard let self = self, self.listenMode == .wakeWord, self.isWakeWordListening else { return }
            // Restart recognition silently
            self.stopListeningInternal()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                guard let self = self, self.listenMode == .wakeWord else { return }
                self.startListeningInternal()
            }
        }
    }

    /// Stop wake word listening
    func stopWakeWordListening() {
        wakeWordRestartTimer?.invalidate()
        wakeWordRestartTimer = nil
        isWakeWordListening = false
        if listenMode == .wakeWord {
            stopListeningInternal()
        }
    }

    /// Switch to active full listening mode (after "oye" detected)
    func switchToActiveListening() {
        stopWakeWordListening()
        listenMode = .active
        startListening()
    }

    /// Switch back to wake word mode (after "bye" detected)
    func switchToWakeWordMode() {
        stopListening()
        stopSpeaking()
        listenMode = .wakeWord
        startWakeWordListening()
    }

    // MARK: - Start / Stop Listening

    func startListening() {
        guard !isListening else { return }

        // Check authorization
        guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
            requestPermissions { [weak self] granted in
                if granted {
                    self?.startListening()
                } else {
                    self?.chatPopover?.appendMessage(from: "pet", text: "⚠️ I need microphone and speech recognition permissions. Please enable them in System Settings → Privacy & Security.")
                }
            }
            return
        }

        listenMode = .active
        startListeningInternal()
    }

    /// Internal: starts the audio engine + recognition task
    private func startListeningInternal() {
        guard let recognizer = speechRecognizer, recognizer.isAvailable else {
            chatPopover?.appendMessage(from: "pet", text: "⚠️ Speech recognition is not available right now.")
            return
        }

        // Stop any existing task
        stopListeningInternal()

        // Create recognition request
        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let request = recognitionRequest else { return }
        request.shouldReportPartialResults = true

        // Start audio engine
        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { [weak self] buffer, _ in
            self?.recognitionRequest?.append(buffer)
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            return
        }

        isListening = true
        lastTranscription = ""

        let currentMode = listenMode

        // Start recognition task
        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self = self else { return }

            if let result = result {
                let text = result.bestTranscription.formattedString

                if currentMode == .wakeWord {
                    // In wake word mode: only look for "oye"
                    let lower = text.lowercased()
                    if lower.contains("oye") || lower.contains("oi") || lower.contains("o.y.e") || lower.contains("oye!") || lower.contains("hey joni") {
                        // Wake word detected!
                        DispatchQueue.main.async {
                            self.stopListeningInternal()
                            self.isWakeWordListening = false
                            self.onWakeWord?()
                        }
                        return
                    }
                } else {
                    // Active mode: normal command processing
                    self.lastTranscription = text

                    // Check for "bye" to sleep
                    let lower = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
                    if lower == "bye" || lower == "bye bye" || lower == "bye joni" || lower == "goodbye" || lower.hasSuffix(" bye") {
                        self.silenceTimer?.invalidate()
                        DispatchQueue.main.async {
                            self.onSleepWord?()
                        }
                        return
                    }

                    // Reset silence timer — commit after 1.5s of silence
                    self.silenceTimer?.invalidate()
                    self.silenceTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: false) { [weak self] _ in
                        guard let self = self, self.isListening, self.listenMode == .active else { return }
                        let finalText = self.lastTranscription.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !finalText.isEmpty {
                            self.onVoiceCommand?(finalText)
                            self.lastTranscription = ""
                        }
                    }

                    if result.isFinal {
                        self.silenceTimer?.invalidate()
                        let finalText = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !finalText.isEmpty {
                            self.onVoiceCommand?(finalText)
                        }
                        self.lastTranscription = ""
                    }
                }
            }

            if error != nil {
                self.stopListeningInternal()
                // If we were in wake word mode, auto-restart
                if currentMode == .wakeWord && self.isWakeWordListening {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                        guard let self = self, self.listenMode == .wakeWord else { return }
                        self.startListeningInternal()
                    }
                }
            }
        }
    }

    func stopListening() {
        silenceTimer?.invalidate()
        silenceTimer = nil
        stopListeningInternal()
    }

    private func stopListeningInternal() {
        silenceTimer?.invalidate()
        silenceTimer = nil

        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()

        recognitionRequest = nil
        recognitionTask = nil
        isListening = false
    }

    func toggleListening() {
        if isListening {
            stopListening()
        } else {
            startListening()
        }
    }

    // MARK: - Text-to-Speech

    /// Speak a response out loud.
    func speak(_ text: String) {
        // Strip emoji for cleaner speech
        let cleaned = text.unicodeScalars.filter { !$0.properties.isEmoji || $0.properties.isEmojiPresentation == false }
            .map { String($0) }
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleaned.isEmpty else { return }

        // Pause listening so the mic doesn't pick up the pet's own voice
        if isListening {
            wasListeningBeforeSpeaking = true
            stopListeningInternal()
        } else if isWakeWordListening {
            wasListeningBeforeSpeaking = true
            stopListeningInternal()
        }

        let utterance = AVSpeechUtterance(string: cleaned)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 1.05
        utterance.pitchMultiplier = 1.15 // Slightly higher pitch for a cute pet voice

        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    /// Stop any ongoing speech.
    func stopSpeaking() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
    }

    // MARK: - AVSpeechSynthesizerDelegate

    /// Called when the synthesizer finishes speaking — auto-resume listening
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.isSpeaking = false
            self.chatPopover?.stopSpeakButton?.isHidden = true
            // Resume listening after a short delay so we don't catch tail-end audio
            if self.wasListeningBeforeSpeaking {
                self.wasListeningBeforeSpeaking = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    guard let self = self, !self.isSpeaking else { return }
                    if self.listenMode == .active {
                        self.startListeningInternal()
                    } else if self.listenMode == .wakeWord {
                        self.startWakeWordListening()
                    }
                }
            }
        }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.isSpeaking = false
            self.chatPopover?.stopSpeakButton?.isHidden = true
            if self.wasListeningBeforeSpeaking {
                self.wasListeningBeforeSpeaking = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                    guard let self = self else { return }
                    if self.listenMode == .active {
                        self.startListeningInternal()
                    } else if self.listenMode == .wakeWord {
                        self.startWakeWordListening()
                    }
                }
            }
        }
    }

    deinit {
        stopListening()
        stopSpeaking()
    }
}
