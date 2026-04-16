import AppKit

let app = NSApplication.shared

// No dock icon, but status bar item will still show
NSApp.setActivationPolicy(.accessory)

let delegate = AppDelegate()
app.delegate = delegate

// Ensure status bar is created after the run loop starts
DispatchQueue.main.async {
    delegate.setupMenuBar()
}

app.run()
