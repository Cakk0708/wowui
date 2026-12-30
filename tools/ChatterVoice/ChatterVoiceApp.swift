import AppKit
import ApplicationServices
import AVFoundation
import Foundation
import GameController
import Speech

// MARK: - Preferences & Types

enum PTTButton: String, CaseIterable {
    case r3 = "r3"
    case l3 = "l3"
    case options = "options"
    case ltR3 = "lt+r3"

    var title: String {
        switch self {
        case .r3: return "按住右摇杆 R3（默认）"
        case .l3: return "按住左摇杆 L3"
        case .options: return "按住视图/Select 键"
        case .ltR3: return "按住 LT + 右摇杆 R3"
        }
    }
}

enum PasteShortcut: String, CaseIterable {
    case cmdV = "cmd+v"
    case ctrlV = "ctrl+v"

    var title: String {
        switch self {
        case .cmdV: return "Command + V（macOS 默认）"
        case .ctrlV: return "Control + V（开启 Command 作 Control 时）"
        }
    }

    var flags: CGEventFlags {
        switch self {
        case .cmdV: return .maskCommand
        case .ctrlV: return .maskControl
        }
    }
}

// MARK: - WoW Hotwords & Homophone Post-Correction

struct HotwordConfig: Codable {
    var contextualWords: [String]
    var replacements: [String: String]
}

final class HotwordManager {
    static let shared = HotwordManager()

    let configFileURL: URL
    private(set) var config: HotwordConfig

    private static let defaultConfig = HotwordConfig(
        contextualWords: [
            "怒焰峡谷", "哀嚎洞穴", "死亡矿井", "影牙城堡", "黑暗深渊", "监狱", "诺莫瑞根",
            "剃刀沼泽", "血色修道院", "剃刀高地", "奥达曼", "祖尔法拉克", "玛拉顿", "神庙",
            "黑石深渊", "黑石塔", "斯坦索姆", "通灵学院", "熔火之心", "奥妮克希亚", "黑翼之巢",
            "法师", "术士", "牧师", "战士", "圣骑士", "萨满", "猎人", "潜行者", "盗贼", "德鲁伊",
            "回蓝", "等回蓝", "空蓝", "组我", "求组", "拉我", "集合石", "开门", "搓水", "面包",
            "治疗石", "灵魂石", "绑灵魂石", "上魔甲", "拍爪子", "加耐力", "加智力", "集火",
            "羊一下", "闷棍", "恐惧", "打断", "驱散", "解诅咒", "解毒", "巡逻怪", "OT", "ADD", "DPS", "BUFF"
        ],
        replacements: [
            "怒炎峡谷": "怒焰峡谷",
            "怒炎": "怒焰",
            "哀号洞穴": "哀嚎洞穴",
            "血色修道院儿": "血色修道院",
            "祖尔法拉客": "祖尔法拉克",
            "斯坦索母": "斯坦索姆",
            "回篮": "回蓝",
            "回兰": "回蓝",
            "空篮": "空蓝",
            "组喔": "组我",
            "拉喔": "拉我",
            "集合时": "集合石",
            "灵魂时": "灵魂石",
            "治疗时": "治疗石"
        ]
    )

    private init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("ChatterVoice", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.configFileURL = dir.appendingPathComponent("hotwords.json")
        self.config = HotwordManager.defaultConfig
        loadOrCreate()
    }

    func loadOrCreate() {
        if FileManager.default.fileExists(atPath: configFileURL.path),
           let data = try? Data(contentsOf: configFileURL),
           let decoded = try? JSONDecoder().decode(HotwordConfig.self, from: data) {
            self.config = decoded
            return
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(HotwordManager.defaultConfig) {
            try? data.write(to: configFileURL, options: .atomic)
        }
        self.config = HotwordManager.defaultConfig
    }

    func applyCorrections(_ raw: String) -> String {
        var out = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !out.isEmpty else { return "" }
        // Apply longer keys first so multi-char terms win over substrings
        let sortedPairs = config.replacements.sorted { $0.key.count > $1.key.count }
        for (wrong, right) in sortedPairs where !wrong.isEmpty {
            out = out.replacingOccurrences(of: wrong, with: right)
        }
        return out
    }
}

// MARK: - Non-Activating Floating HUD Capsule (Zero Focus Steal)

@MainActor
final class SpeechHUDPanel {
    private let panel: NSPanel
    private let label: NSTextField
    private var hideWorkItem: DispatchWorkItem?

    init() {
        let rect = NSRect(x: 32, y: 235, width: 420, height: 38)
        let p = NSPanel(
            contentRect: rect,
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = .statusBar
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.ignoresMouseEvents = true
        p.hidesOnDeactivate = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        let container = NSVisualEffectView(frame: NSRect(origin: .zero, size: rect.size))
        container.material = .hudWindow
        container.blendingMode = .behindWindow
        container.state = .active
        container.wantsLayer = true
        container.layer?.cornerRadius = 10
        container.layer?.masksToBounds = true
        container.layer?.borderWidth = 1.2
        container.layer?.borderColor = NSColor(calibratedRed: 0.30, green: 0.80, blue: 1.0, alpha: 0.85).cgColor

        let tf = NSTextField(labelWithString: "")
        tf.frame = NSRect(x: 14, y: 8, width: rect.width - 28, height: 22)
        tf.font = NSFont.systemFont(ofSize: 14, weight: .medium)
        tf.textColor = .white
        tf.lineBreakMode = .byTruncatingHead
        container.addSubview(tf)

        p.contentView = container
        self.panel = p
        self.label = tf
    }

    func showListening(partialText: String) {
        hideWorkItem?.cancel()
        if let layer = panel.contentView?.layer {
            layer.borderColor = NSColor(calibratedRed: 1.0, green: 0.34, blue: 0.34, alpha: 0.92).cgColor
        }
        if partialText.isEmpty {
            label.stringValue = "🔴 正在聆听（松开 R3 自动上屏，按 B 取消）…"
        } else {
            label.stringValue = "🔴 \(partialText)"
        }
        positionAboveBottomLeft()
        if !panel.isVisible {
            panel.orderFrontRegardless()
        }
    }

    func flashResult(_ message: String, borderColor: NSColor, duration: TimeInterval = 0.55) {
        hideWorkItem?.cancel()
        if let layer = panel.contentView?.layer {
            layer.borderColor = borderColor.cgColor
        }
        label.stringValue = message
        positionAboveBottomLeft()
        if !panel.isVisible {
            panel.orderFrontRegardless()
        }
        let item = DispatchWorkItem { [weak self] in
            self?.panel.orderOut(nil)
        }
        hideWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: item)
    }

    func hideImmediately() {
        hideWorkItem?.cancel()
        panel.orderOut(nil)
    }

    private func positionAboveBottomLeft() {
        let screen = NSScreen.main ?? NSScreen.screens.first
        guard let vf = screen?.frame else { return }
        let origin = NSPoint(x: vf.minX + 26, y: vf.minY + 235)
        panel.setFrameOrigin(origin)
    }
}

// MARK: - LaunchAgent Helper (1-Click Auto-Start at Login)

enum LaunchAgentManager {
    private static let label = "com.wowui.chattervoice"

    private static var plistURL: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }

    static var isEnabled: Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    static func setEnabled(_ enable: Bool) -> Bool {
        let fm = FileManager.default
        if !enable {
            try? fm.removeItem(at: plistURL)
            return true
        }
        guard let execPath = Bundle.main.executablePath else { return false }
        let dir = plistURL.deletingLastPathComponent()
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let dict: [String: Any] = [
            "Label": label,
            "ProgramArguments": [execPath],
            "RunAtLoad": true,
            "KeepAlive": false,
            "ProcessType": "Interactive",
        ]
        let data = try? PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0)
        guard let plistData = data else { return false }
        do {
            try plistData.write(to: plistURL, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}

// MARK: - Isolated Push-to-Talk ASR Session Engine

@MainActor
final class PushToTalkEngine {
    private final class ActiveSession {
        let id = UUID()
        let startedAt = ProcessInfo.processInfo.systemUptime
        let request: SFSpeechAudioBufferRecognitionRequest
        var task: SFSpeechRecognitionTask?
        var latestTranscript: String = ""
        var finalized = false

        init(request: SFSpeechAudioBufferRecognitionRequest) {
            self.request = request
        }
    }

    private let audioEngine = AVAudioEngine()
    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN"))
    private let hud = SpeechHUDPanel()
    private var activeSession: ActiveSession?

    var onStatusChanged: (() -> Void)?
    private(set) var isRecording = false
    private(set) var lastRecognizedText: String = "（暂无）"

    var pasteShortcut: PasteShortcut {
        get {
            let raw = UserDefaults.standard.string(forKey: "pasteShortcut") ?? PasteShortcut.cmdV.rawValue
            return PasteShortcut(rawValue: raw) ?? .cmdV
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "pasteShortcut")
        }
    }

    func startSession() {
        // Always tear down any previous lingering resources so sessions NEVER cross-contaminate!
        abortSessionSilently()

        guard let recognizer = recognizer, recognizer.isAvailable else {
            hud.flashResult("⚠️ 离线语音识别不可用，请在菜单栏检查权限", borderColor: .systemOrange, duration: 1.2)
            return
        }

        HotwordManager.shared.loadOrCreate()
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        if #available(macOS 13.0, *) {
            req.addsPunctuation = false
        }
        if recognizer.supportsOnDeviceRecognition {
            req.requiresOnDeviceRecognition = true
        }
        req.contextualStrings = HotwordManager.shared.config.contextualWords

        let session = ActiveSession(request: req)
        let sessionID = session.id
        activeSession = session

        let inputNode = audioEngine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak req] buffer, _ in
            req?.append(buffer)
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            inputNode.removeTap(onBus: 0)
            activeSession = nil
            hud.flashResult("⚠️ 麦克风启动失败，请检查麦克风权限", borderColor: .systemRed, duration: 1.2)
            return
        }

        isRecording = true
        onStatusChanged?()
        hud.showListening(partialText: "")

        session.task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            let transcript = result?.bestTranscription.formattedString ?? ""
            let isFinal = result?.isFinal ?? false
            let hasError = (error != nil)
            Task { @MainActor [weak self] in
                guard let self = self, let cur = self.activeSession, cur.id == sessionID, !cur.finalized else {
                    return
                }
                if !transcript.isEmpty {
                    cur.latestTranscript = transcript
                    if self.isRecording {
                        self.hud.showListening(partialText: transcript)
                    }
                }
                if isFinal || (hasError && !self.isRecording) {
                    self.commitAndFinishSession(sessionID: sessionID)
                }
            }
        }
    }

    func finishAndPasteSession() {
        guard let cur = activeSession, isRecording else { return }
        let sessionID = cur.id
        let heldDuration = ProcessInfo.processInfo.systemUptime - cur.startedAt
        isRecording = false
        onStatusChanged?()

        // Ignore ultra-short accidental thumbstick taps (< 180ms)
        if heldDuration < 0.18 {
            abortSessionSilently()
            hud.hideImmediately()
            return
        }

        // Capture 170ms tail audio so the final syllable isn't clipped on button release
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.17) { [weak self] in
            guard let self = self, let active = self.activeSession, active.id == sessionID, !active.finalized else {
                return
            }
            self.stopAudioCaptureOnly()
            active.request.endAudio()

            // Hard deadline (380ms) so text pastes swiftly even if final callback takes longer
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.38) { [weak self] in
                self?.commitAndFinishSession(sessionID: sessionID)
            }
        }
    }

    func cancelSessionByUser() {
        guard activeSession != nil else { return }
        abortSessionSilently()
        hud.flashResult("⚪ 已取消本次语音", borderColor: .systemGray, duration: 0.4)
    }

    private func commitAndFinishSession(sessionID: UUID) {
        guard let cur = activeSession, cur.id == sessionID, !cur.finalized else { return }
        cur.finalized = true
        let rawText = cur.latestTranscript
        abortSessionSilently()

        let corrected = HotwordManager.shared.applyCorrections(rawText)
        guard !corrected.isEmpty else {
            hud.flashResult("⚪ 未检测到语音内容", borderColor: .systemGray, duration: 0.45)
            return
        }

        lastRecognizedText = corrected
        onStatusChanged?()
        pasteTextIntoFrontmostWoW(corrected)
        hud.flashResult("✅ \(corrected)", borderColor: NSColor(calibratedRed: 0.28, green: 0.90, blue: 0.55, alpha: 0.95), duration: 0.55)
    }

    private func stopAudioCaptureOnly() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
    }

    private func abortSessionSilently() {
        stopAudioCaptureOnly()
        if let cur = activeSession {
            cur.finalized = true
            cur.request.endAudio()
            cur.task?.cancel()
            cur.task = nil
        }
        activeSession = nil
        if isRecording {
            isRecording = false
            onStatusChanged?()
        }
    }

    private func pasteTextIntoFrontmostWoW(_ text: String) {
        let pb = NSPasteboard.general
        let savedString = pb.string(forType: .string)

        pb.clearContents()
        pb.setString(text, forType: .string)

        // Virtual key 9 = ANSI 'V'
        let vKeyCode: CGKeyCode = 9
        let flags = pasteShortcut.flags
        if let src = CGEventSource(stateID: .hidSystemState),
           let down = CGEvent(keyboardEventSource: src, virtualKey: vKeyCode, keyDown: true),
           let up = CGEvent(keyboardEventSource: src, virtualKey: vKeyCode, keyDown: false) {
            down.flags = flags
            up.flags = flags
            down.post(tap: .cghidEventTap)
            usleep(18_000)
            up.post(tap: .cghidEventTap)
        }

        // Restore user's previous clipboard after WoW reads the paste
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            if pb.string(forType: .string) == text {
                pb.clearContents()
                if let prev = savedString {
                    pb.setString(prev, forType: .string)
                }
            }
        }
    }
}

// MARK: - Menu Bar Application Delegate

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private let pttEngine = PushToTalkEngine()
    private var boundControllers = Set<ObjectIdentifier>()

    private var controllerMenuItem: NSMenuItem!
    private var permissionMenuItem: NSMenuItem!
    private var lastTextMenuItem: NSMenuItem!
    private var autoLaunchMenuItem: NSMenuItem!
    private var buttonMenuItems: [PTTButton: NSMenuItem] = [:]
    private var pasteMenuItems: [PasteShortcut: NSMenuItem] = [:]

    private var selectedButton: PTTButton {
        get {
            let raw = UserDefaults.standard.string(forKey: "pttButton") ?? PTTButton.r3.rawValue
            return PTTButton(rawValue: raw) ?? .r3
        }
        set {
            UserDefaults.standard.set(newValue.rawValue, forKey: "pttButton")
            rebindAllControllers()
            refreshMenuState()
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupStatusBar()
        pttEngine.onStatusChanged = { [weak self] in
            self?.refreshMenuState()
        }
        requestAllPermissions(promptAccessibility: true)
        startGamepadMonitoring()
    }

    private func setupStatusBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        updateStatusIcon()

        let menu = NSMenu()

        let titleItem = NSMenuItem(title: "ChatterVoice · 魔兽手柄离线语音 (按住说话)", action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)

        controllerMenuItem = NSMenuItem(title: "🎮 手柄：等待连接…", action: nil, keyEquivalent: "")
        controllerMenuItem.isEnabled = false
        menu.addItem(controllerMenuItem)

        permissionMenuItem = NSMenuItem(title: "🔐 权限：正在检测…", action: #selector(recheckPermissionsClicked), keyEquivalent: "")
        permissionMenuItem.target = self
        menu.addItem(permissionMenuItem)

        lastTextMenuItem = NSMenuItem(title: "📝 最近上屏：（暂无）", action: nil, keyEquivalent: "")
        lastTextMenuItem.isEnabled = false
        menu.addItem(lastTextMenuItem)

        menu.addItem(.separator())

        autoLaunchMenuItem = NSMenuItem(title: "开机自动后台启动", action: #selector(toggleAutoLaunch), keyEquivalent: "")
        autoLaunchMenuItem.target = self
        menu.addItem(autoLaunchMenuItem)

        // Trigger button submenu
        let btnParent = NSMenuItem(title: "手柄按住说话按键", action: nil, keyEquivalent: "")
        let btnSub = NSMenu()
        for b in PTTButton.allCases {
            let item = NSMenuItem(title: b.title, action: #selector(selectTriggerButton(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = b.rawValue
            btnSub.addItem(item)
            buttonMenuItems[b] = item
        }
        btnParent.submenu = btnSub
        menu.addItem(btnParent)

        // Paste shortcut submenu
        let pasteParent = NSMenuItem(title: "上屏粘贴快捷键", action: nil, keyEquivalent: "")
        let pasteSub = NSMenu()
        for p in PasteShortcut.allCases {
            let item = NSMenuItem(title: p.title, action: #selector(selectPasteShortcut(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = p.rawValue
            pasteSub.addItem(item)
            pasteMenuItems[p] = item
        }
        pasteParent.submenu = pasteSub
        menu.addItem(pasteParent)

        let hotwordItem = NSMenuItem(title: "编辑魔兽热词与纠错词表 (hotwords.json)…", action: #selector(openHotwordsFile), keyEquivalent: "")
        hotwordItem.target = self
        menu.addItem(hotwordItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 ChatterVoice", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        refreshMenuState()
    }

    private func updateStatusIcon() {
        guard let button = statusItem.button else { return }
        let symbolName = pttEngine.isRecording ? "waveform.circle.fill" : "mic.fill"
        if let img = NSImage(systemSymbolName: symbolName, accessibilityDescription: "ChatterVoice") {
            img.isTemplate = !pttEngine.isRecording
            button.image = img
            button.title = pttEngine.isRecording ? " 聆听" : ""
        } else {
            button.title = pttEngine.isRecording ? "🔴" : "🎤"
        }
    }

    private func refreshMenuState() {
        updateStatusIcon()

        let ctrls = GCController.controllers()
        if ctrls.isEmpty {
            controllerMenuItem?.title = "🎮 手柄：等待连接（蓝牙开机即自动挂载）"
        } else {
            let names = ctrls.map { $0.vendorName ?? "GamePad" }.joined(separator: ", ")
            controllerMenuItem?.title = "🎮 手柄：已连接 (\(names))"
        }

        let axOK = AXIsProcessTrusted()
        let micOK = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        let spOK = SFSpeechRecognizer.authorizationStatus() == .authorized
        if axOK && micOK && spOK {
            permissionMenuItem?.title = "🔐 权限：✅ 麦克风 / 离线语音 / 辅助功能 全部就绪"
        } else {
            var missing: [String] = []
            if !micOK { missing.append("麦克风") }
            if !spOK { missing.append("语音识别") }
            if !axOK { missing.append("辅助功能") }
            permissionMenuItem?.title = "⚠️ 缺少权限：\(missing.joined(separator: "、"))（点击重新授权）"
        }

        let preview = pttEngine.lastRecognizedText
        let clipped = preview.count > 22 ? String(preview.prefix(22)) + "…" : preview
        lastTextMenuItem?.title = "📝 最近上屏：\(clipped)"

        autoLaunchMenuItem?.state = LaunchAgentManager.isEnabled ? .on : .off

        let curBtn = selectedButton
        for (b, item) in buttonMenuItems {
            item.state = (b == curBtn) ? .on : .off
        }
        let curPaste = pttEngine.pasteShortcut
        for (p, item) in pasteMenuItems {
            item.state = (p == curPaste) ? .on : .off
        }
    }

    private func requestAllPermissions(promptAccessibility: Bool) {
        if promptAccessibility {
            let key = "AXTrustedCheckOptionPrompt" as CFString
            let opts = [key: true as CFBoolean] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(opts)
        }

        AVCaptureDevice.requestAccess(for: .audio) { _ in
            Task { @MainActor [weak self] in
                self?.refreshMenuState()
            }
        }

        SFSpeechRecognizer.requestAuthorization { _ in
            Task { @MainActor [weak self] in
                self?.refreshMenuState()
            }
        }
    }

    // MARK: - Gamepad Background Monitoring

    private func startGamepadMonitoring() {
        GCController.shouldMonitorBackgroundEvents = true
        GCController.startWirelessControllerDiscovery(completionHandler: nil)

        NotificationCenter.default.addObserver(
            forName: .GCControllerDidConnect,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let ctrl = note.object as? GCController
            Task { @MainActor [weak self] in
                if let c = ctrl { self?.bindController(c) }
                self?.refreshMenuState()
            }
        }

        NotificationCenter.default.addObserver(
            forName: .GCControllerDidDisconnect,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let ctrlId = (note.object as? GCController).map { ObjectIdentifier($0) }
            Task { @MainActor [weak self] in
                if let id = ctrlId { self?.boundControllers.remove(id) }
                self?.refreshMenuState()
            }
        }

        rebindAllControllers()
    }

    private func rebindAllControllers() {
        boundControllers.removeAll()
        for ctrl in GCController.controllers() {
            bindController(ctrl)
        }
    }

    private func isWoWFrontmost() -> Bool {
        guard let app = NSWorkspace.shared.frontmostApplication else { return false }
        if let bid = app.bundleIdentifier?.lowercased(),
           bid == "com.blizzard.worldofwarcraft" || bid.contains("worldofwarcraft") {
            return true
        }
        if let name = app.localizedName?.lowercased(),
           name == "wow" || name.contains("world of warcraft") || name.contains("魔兽世界") {
            return true
        }
        return false
    }

    private func bindController(_ controller: GCController) {
        let id = ObjectIdentifier(controller)
        guard !boundControllers.contains(id), let gp = controller.extendedGamepad else { return }
        boundControllers.insert(id)

        // Clear previous handlers before re-assigning
        gp.rightThumbstickButton?.pressedChangedHandler = nil
        gp.leftThumbstickButton?.pressedChangedHandler = nil
        gp.buttonOptions?.pressedChangedHandler = nil

        let targetBtn: GCControllerButtonInput?
        switch selectedButton {
        case .r3, .ltR3:
            targetBtn = gp.rightThumbstickButton
        case .l3:
            targetBtn = gp.leftThumbstickButton
        case .options:
            targetBtn = gp.buttonOptions
        }

        var isHeld = false
        targetBtn?.pressedChangedHandler = { [weak self, weak gp] _, _, pressed in
            let ltValue = gp?.leftTrigger.value ?? 0
            Task { @MainActor [weak self] in
                guard let self = self else { return }
                if pressed && !isHeld {
                    guard self.isWoWFrontmost() else { return }
                    if self.selectedButton == .ltR3 && ltValue <= 0.45 {
                        return
                    }
                    isHeld = true
                    self.pttEngine.startSession()
                } else if !pressed && isHeld {
                    isHeld = false
                    self.pttEngine.finishAndPasteSession()
                }
            }
        }

        // Pressing B while holding PTT cancels current recording immediately without pasting
        gp.buttonB.pressedChangedHandler = { [weak self] _, _, pressed in
            guard pressed else { return }
            Task { @MainActor [weak self] in
                guard let self = self, self.pttEngine.isRecording else { return }
                isHeld = false
                self.pttEngine.cancelSessionByUser()
            }
        }
    }

    // MARK: - Menu Actions

    @objc private func recheckPermissionsClicked() {
        requestAllPermissions(promptAccessibility: true)
        if !AXIsProcessTrusted() {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            }
        }
        refreshMenuState()
    }

    @objc private func toggleAutoLaunch() {
        let target = !LaunchAgentManager.isEnabled
        _ = LaunchAgentManager.setEnabled(target)
        refreshMenuState()
    }

    @objc private func selectTriggerButton(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let b = PTTButton(rawValue: raw) {
            selectedButton = b
        }
    }

    @objc private func selectPasteShortcut(_ sender: NSMenuItem) {
        if let raw = sender.representedObject as? String, let p = PasteShortcut(rawValue: raw) {
            pttEngine.pasteShortcut = p
            refreshMenuState()
        }
    }

    @objc private func openHotwordsFile() {
        HotwordManager.shared.loadOrCreate()
        NSWorkspace.shared.open(HotwordManager.shared.configFileURL)
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}

// MARK: - Entry Point

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
