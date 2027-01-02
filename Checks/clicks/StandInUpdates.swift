import SwiftUI
@MainActor @Observable final class AppUpdates { var canInstall = true; var canCheck = true; var isAutomatic = true; var lastCheck: Date?; func check() { lastCheck = .now } }
