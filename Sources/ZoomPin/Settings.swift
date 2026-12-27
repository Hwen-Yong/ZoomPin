import SwiftUI
import Carbon

enum ShortcutAction: String, CaseIterable, Codable, Hashable, Identifiable {
    case capture, zoom, draw, liveZoom, togglePins, closePins

    var id: String { rawValue }

    var hotKeyID: UInt32 {
        switch self {
        case .capture: return 0
        case .zoom: return 1
        case .draw: return 2
        case .liveZoom: return 3
        case .togglePins: return 4
        case .closePins: return 5
        }
    }

    init?(hotKeyID: UInt32) {
        guard let match = Self.allCases.first(where: { $0.hotKeyID == hotKeyID }) else { return nil }
        self = match
    }

    init?(mode: Mode) {
        switch mode {
        case .capture: self = .capture
        case .zoom: self = .zoom
        case .draw: self = .draw
        }
    }

    var mode: Mode? {
        switch self {
        case .capture: return .capture
        case .zoom: return .zoom
        case .draw: return .draw
        case .liveZoom, .togglePins, .closePins: return nil
        }
    }

    var title: String {
        switch self {
        case .capture: return "区域截图"
        case .zoom: return "定格缩放"
        case .draw: return "屏幕批注"
        case .liveZoom: return "实时缩放"
        case .togglePins: return "隐藏/显示贴图"
        case .closePins: return "关闭全部贴图"
        }
    }

    var icon: String {
        switch self {
        case .capture: return "viewfinder"
        case .zoom: return "plus.magnifyingglass"
        case .draw: return "pencil.tip"
        case .liveZoom: return "livephoto"
        case .togglePins: return "eye.slash"
        case .closePins: return "xmark.square"
        }
    }

    var defaultShortcut: Shortcut {
        let mods = UInt32(optionKey | cmdKey)
        switch self {
        case .capture: return Shortcut(keyCode: UInt32(kVK_ANSI_1), modifiers: mods)
        case .zoom: return Shortcut(keyCode: UInt32(kVK_ANSI_2), modifiers: mods)
        case .draw: return Shortcut(keyCode: UInt32(kVK_ANSI_3), modifiers: mods)
        case .liveZoom: return Shortcut(keyCode: UInt32(kVK_ANSI_4), modifiers: mods)
        case .togglePins: return Shortcut(keyCode: UInt32(kVK_ANSI_5), modifiers: mods)
        case .closePins: return Shortcut(keyCode: UInt32(kVK_ANSI_6), modifiers: mods)
        }
    }
}

struct Shortcut: Codable, Hashable {
    static let validModifierMask = UInt32(controlKey | optionKey | shiftKey | cmdKey)

    static let keyNames: [UInt32: String] = [
        UInt32(kVK_ANSI_A): "A", UInt32(kVK_ANSI_B): "B", UInt32(kVK_ANSI_C): "C",
        UInt32(kVK_ANSI_D): "D", UInt32(kVK_ANSI_E): "E", UInt32(kVK_ANSI_F): "F",
        UInt32(kVK_ANSI_G): "G", UInt32(kVK_ANSI_H): "H", UInt32(kVK_ANSI_I): "I",
        UInt32(kVK_ANSI_J): "J", UInt32(kVK_ANSI_K): "K", UInt32(kVK_ANSI_L): "L",
        UInt32(kVK_ANSI_M): "M", UInt32(kVK_ANSI_N): "N", UInt32(kVK_ANSI_O): "O",
        UInt32(kVK_ANSI_P): "P", UInt32(kVK_ANSI_Q): "Q", UInt32(kVK_ANSI_R): "R",
        UInt32(kVK_ANSI_S): "S", UInt32(kVK_ANSI_T): "T", UInt32(kVK_ANSI_U): "U",
        UInt32(kVK_ANSI_V): "V", UInt32(kVK_ANSI_W): "W", UInt32(kVK_ANSI_X): "X",
        UInt32(kVK_ANSI_Y): "Y", UInt32(kVK_ANSI_Z): "Z",
        UInt32(kVK_ANSI_0): "0", UInt32(kVK_ANSI_1): "1", UInt32(kVK_ANSI_2): "2",
        UInt32(kVK_ANSI_3): "3", UInt32(kVK_ANSI_4): "4", UInt32(kVK_ANSI_5): "5",
        UInt32(kVK_ANSI_6): "6", UInt32(kVK_ANSI_7): "7", UInt32(kVK_ANSI_8): "8",
        UInt32(kVK_ANSI_9): "9",
        UInt32(kVK_F1): "F1", UInt32(kVK_F2): "F2", UInt32(kVK_F3): "F3",
        UInt32(kVK_F4): "F4", UInt32(kVK_F5): "F5", UInt32(kVK_F6): "F6",
        UInt32(kVK_F7): "F7", UInt32(kVK_F8): "F8", UInt32(kVK_F9): "F9",
        UInt32(kVK_F10): "F10", UInt32(kVK_F11): "F11", UInt32(kVK_F12): "F12",
        UInt32(kVK_ANSI_Minus): "-", UInt32(kVK_ANSI_Equal): "=",
        UInt32(kVK_ANSI_LeftBracket): "[", UInt32(kVK_ANSI_RightBracket): "]",
        UInt32(kVK_ANSI_Backslash): "\\", UInt32(kVK_ANSI_Semicolon): ";",
        UInt32(kVK_ANSI_Quote): "'", UInt32(kVK_ANSI_Comma): ",",
        UInt32(kVK_ANSI_Period): ".", UInt32(kVK_ANSI_Slash): "/",
        UInt32(kVK_ANSI_Grave): "`",
        UInt32(kVK_Space): "Space", UInt32(kVK_Return): "↩", UInt32(kVK_Tab): "⇥",
        UInt32(kVK_Delete): "⌫", UInt32(kVK_ForwardDelete): "⌦",
        UInt32(kVK_LeftArrow): "←", UInt32(kVK_RightArrow): "→",
        UInt32(kVK_UpArrow): "↑", UInt32(kVK_DownArrow): "↓",
        UInt32(kVK_Home): "Home", UInt32(kVK_End): "End",
        UInt32(kVK_PageUp): "PgUp", UInt32(kVK_PageDown): "PgDn"
    ]

    var keyCode: UInt32
    var modifiers: UInt32

    var isValid: Bool {
        (modifiers & Self.validModifierMask) != 0 && Self.keyNames[keyCode] != nil
    }

    static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var m: UInt32 = 0
        if flags.contains(.control) { m |= UInt32(controlKey) }
        if flags.contains(.option) { m |= UInt32(optionKey) }
        if flags.contains(.shift) { m |= UInt32(shiftKey) }
        if flags.contains(.command) { m |= UInt32(cmdKey) }
        return m
    }

    static func modifierSymbols(_ modifiers: UInt32) -> String {
        var s = ""
        if (modifiers & UInt32(controlKey)) != 0 { s += "⌃" }
        if (modifiers & UInt32(optionKey)) != 0 { s += "⌥" }
        if (modifiers & UInt32(shiftKey)) != 0 { s += "⇧" }
        if (modifiers & UInt32(cmdKey)) != 0 { s += "⌘" }
        return s
    }

    // AppKit expects one character, including for function and navigation keys.
    private static let menuSpecialKeys: [Int: NSEvent.SpecialKey] = [
        kVK_F1: .f1, kVK_F2: .f2, kVK_F3: .f3, kVK_F4: .f4,
        kVK_F5: .f5, kVK_F6: .f6, kVK_F7: .f7, kVK_F8: .f8,
        kVK_F9: .f9, kVK_F10: .f10, kVK_F11: .f11, kVK_F12: .f12,
        kVK_LeftArrow: .leftArrow, kVK_RightArrow: .rightArrow,
        kVK_UpArrow: .upArrow, kVK_DownArrow: .downArrow,
        kVK_Home: .home, kVK_End: .end, kVK_PageUp: .pageUp, kVK_PageDown: .pageDown,
        kVK_Return: .carriageReturn, kVK_Tab: .tab, kVK_Delete: .delete, kVK_ForwardDelete: .deleteForward
    ]

    var menuKeyEquivalent: String {
        if let key = Self.menuSpecialKeys[Int(keyCode)] { return String(key.unicodeScalar) }
        if keyCode == UInt32(kVK_Space) { return " " }
        return Self.keyNames[keyCode]?.lowercased() ?? ""
    }

    var menuModifiers: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if modifiers & UInt32(controlKey) != 0 { flags.insert(.control) }
        if modifiers & UInt32(optionKey) != 0 { flags.insert(.option) }
        if modifiers & UInt32(shiftKey) != 0 { flags.insert(.shift) }
        if modifiers & UInt32(cmdKey) != 0 { flags.insert(.command) }
        return flags
    }

    var label: String {
        Self.modifierSymbols(modifiers) + (Self.keyNames[keyCode] ?? "?")
    }

    static func from(event: NSEvent) -> Shortcut? {
        let mods = carbonModifiers(from: event.modifierFlags)
        let code = UInt32(event.keyCode)
        let s = Shortcut(keyCode: code, modifiers: mods)
        return s.isValid ? s : nil
    }

    func register(for action: ShortcutAction) -> EventHotKeyRef? {
        guard isValid else { return nil }
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(
            keyCode, modifiers & Self.validModifierMask,
            EventHotKeyID(signature: 0x5A50494E, id: action.hotKeyID),
            GetApplicationEventTarget(), 0, &ref
        )
        return status == noErr ? ref : nil
    }
}

private struct LegacyShortcut: Codable {
    var modifier: Int
    var key: Int
}

private struct LegacyPreferences: Codable {
    var shortcuts: [LegacyShortcut]
    var zoom: Double
    var width: Double
    var tool: Int
    var color: Int
}

struct Preferences: Codable, Equatable {
    static let colors: [NSColor] = [.systemRed, .systemYellow, .systemBlue, .systemGreen, .white]
    static let names = ["红色","黄色","蓝色","绿色","白色"]
    static let defaultShortcuts: [ShortcutAction: Shortcut] = Dictionary(
        uniqueKeysWithValues: ShortcutAction.allCases.map { ($0, $0.defaultShortcut) }
    )

    static let defaultLiveZoomScrollModifiers = UInt32(controlKey)

    var shortcuts: [String: Shortcut] = Dictionary(
        uniqueKeysWithValues: ShortcutAction.allCases.map { ($0.rawValue, $0.defaultShortcut) }
    )
    var shortcutsDisabled = false
    var liveZoomScrollModifiers: UInt32 = defaultLiveZoomScrollModifiers
    var zoom = 2.0
    var width = 3.0
    var tool = 0
    var color = 0

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        shortcuts = try c.decodeIfPresent([String: Shortcut].self, forKey: .shortcuts)
            ?? Dictionary(uniqueKeysWithValues: ShortcutAction.allCases.map { ($0.rawValue, $0.defaultShortcut) })
        shortcutsDisabled = try c.decodeIfPresent(Bool.self, forKey: .shortcutsDisabled) ?? false
        liveZoomScrollModifiers = try c.decodeIfPresent(UInt32.self, forKey: .liveZoomScrollModifiers)
            ?? Self.defaultLiveZoomScrollModifiers
        zoom = try c.decodeIfPresent(Double.self, forKey: .zoom) ?? 2.0
        width = try c.decodeIfPresent(Double.self, forKey: .width) ?? 3.0
        tool = try c.decodeIfPresent(Int.self, forKey: .tool) ?? 0
        color = try c.decodeIfPresent(Int.self, forKey: .color) ?? 0
    }

    func shortcut(for action: ShortcutAction) -> Shortcut? {
        shortcuts[action.rawValue]
    }

    mutating func setShortcut(_ shortcut: Shortcut?, for action: ShortcutAction) {
        if let shortcut {
            shortcuts[action.rawValue] = shortcut
        } else {
            shortcuts.removeValue(forKey: action.rawValue)
        }
    }

    static func load(from defaults: UserDefaults) -> Self {
        if let data = defaults.data(forKey: "settings.v2"),
           let p = try? JSONDecoder().decode(Self.self, from: data),
           (1...12).contains(p.zoom), (1...16).contains(p.width),
           colors.indices.contains(p.color), Tool(rawValue: p.tool) != nil,
           (p.liveZoomScrollModifiers & ~Shortcut.validModifierMask) == 0,
           p.shortcuts.values.allSatisfy(\.isValid) {
            return p
        }
        // Migrate from v1 settings if present.
        if let data = defaults.data(forKey: "settings.v1"),
           let old = try? JSONDecoder().decode(LegacyPreferences.self, from: data),
           (1...12).contains(old.zoom), (1...16).contains(old.width),
           colors.indices.contains(old.color), Tool(rawValue: old.tool) != nil {
            let legacyCodes: [UInt32] = [18,19,20,21,23,22,26,28,25,29,
                                         0,11,8,2,14,3,5,4,34,38,40,37,46,45,31,35,12,15,1,17,32,9,13,7,16,6]
            let legacyMods: [UInt32] = [
                UInt32(optionKey | cmdKey), UInt32(controlKey | optionKey),
                UInt32(controlKey | cmdKey), UInt32(shiftKey | cmdKey),
                UInt32(optionKey | shiftKey), UInt32(controlKey | shiftKey),
                UInt32(controlKey | optionKey | cmdKey), UInt32(optionKey | shiftKey | cmdKey)
            ]
            var migrated = Self()
            migrated.zoom = old.zoom
            migrated.width = old.width
            migrated.tool = old.tool
            migrated.color = old.color
            let modes: [ShortcutAction] = [.capture, .zoom, .draw]
            for (i, action) in modes.enumerated() where i < old.shortcuts.count {
                let s = old.shortcuts[i]
                if legacyCodes.indices.contains(s.key), legacyMods.indices.contains(s.modifier) {
                    migrated.setShortcut(Shortcut(keyCode: legacyCodes[s.key], modifiers: legacyMods[s.modifier]), for: action)
                }
            }
            return migrated
        }
        return Self()
    }
}

@MainActor
final class Settings: ObservableObject {
    private let defaults: UserDefaults
    private var registrations = [ShortcutAction: EventHotKeyRef]()
    private var keyMonitor: Any?
    private var flagsMonitor: Any?
    private var scrollMonitor: Any?
    private var peakScrollModifiers: UInt32 = 0
    @Published private var preferences: Preferences
    var values: Preferences {
        get { preferences }
        set {
            guard newValue != preferences else { return }
            preferences = newValue
            defaults.set(try? JSONEncoder().encode(newValue), forKey: "settings.v2")
        }
    }
    @Published private var warningText = ""
    var warning: String {
        get { warningText }
        set { if warningText != newValue { warningText = newValue } }
    }
    @Published var recording: ShortcutAction?
    @Published var recordingScrollModifier = false
    @Published var heldModifiers: UInt32 = 0
    var updateMenu: () -> Void = {}

    var liveZoomScrollLabel: String {
        let mods = values.liveZoomScrollModifiers & Shortcut.validModifierMask
        return mods == 0 ? "" : Shortcut.modifierSymbols(mods)
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        preferences = Preferences.load(from: defaults)
    }

    func configureMenuItem(_ item: NSMenuItem, for action: ShortcutAction, title: String) {
        let shortcut = values.shortcutsDisabled ? nil : values.shortcut(for: action)
        let unavailable = shortcut != nil && registrations[action] == nil
        item.title = unavailable ? title + "（快捷键不可用）" : title
        item.keyEquivalent = unavailable ? "" : (shortcut?.menuKeyEquivalent ?? "")
        item.keyEquivalentModifierMask = unavailable ? [] : (shortcut?.menuModifiers ?? [])
    }

    func label(for action: ShortcutAction) -> String {
        guard let shortcut = values.shortcut(for: action) else { return "" }
        if values.shortcutsDisabled { return shortcut.label }
        return shortcut.label + (registrations[action] == nil ? "（不可用）" : "")
    }

    func label(for mode: Mode) -> String {
        guard let action = ShortcutAction(mode: mode) else { return "" }
        return label(for: action)
    }

    func setShortcutsDisabled(_ disabled: Bool) {
        cancelRecording()
        guard values.shortcutsDisabled != disabled else { return }
        values.shortcutsDisabled = disabled
        registerAll()
    }

    private func unregisterAll() {
        for ref in registrations.values { UnregisterEventHotKey(ref) }
        registrations.removeAll()
    }

    func registerAll() {
        unregisterAll()
        if values.shortcutsDisabled {
            warning = ""
            updateMenu()
            return
        }
        for action in ShortcutAction.allCases {
            if let shortcut = values.shortcut(for: action) {
                registrations[action] = shortcut.register(for: action)
            }
        }
        reportConflicts()
    }

    private func reportConflicts() {
        guard !values.shortcutsDisabled else {
            warning = ""
            updateMenu()
            return
        }
        let failed = ShortcutAction.allCases.filter {
            values.shortcut(for: $0) != nil && registrations[$0] == nil
        }.map(\.title)
        warning = failed.isEmpty ? "" : failed.joined(separator: "、") + "的快捷键不可用，请换一个组合。"
        updateMenu()
    }

    @discardableResult
    func change(_ action: ShortcutAction, to next: Shortcut) -> Bool {
        guard next.isValid else {
            warning = "请至少按下一个修饰键（⌃、⌥、⇧ 或 ⌘）与按键的组合。"
            return false
        }
        if next == values.shortcut(for: action) {
            if values.shortcutsDisabled || registrations[action] != nil {
                reportConflicts()
                return true
            }
        }
        if let conflict = ShortcutAction.allCases.first(where: { $0 != action && values.shortcut(for: $0) == next }) {
            warning = "\(next.label) 已被「\(conflict.title)」占用，原有设置已保留。"
            return false
        }
        if values.shortcutsDisabled {
            values.setShortcut(next, for: action)
            warning = ""
            updateMenu()
            return true
        }
        guard let ref = next.register(for: action) else {
            warning = next.label + " 已被系统或其他应用占用，原有设置已保留。"
            return false
        }
        if let old = registrations[action] { UnregisterEventHotKey(old) }
        registrations[action] = ref
        values.setShortcut(next, for: action)
        reportConflicts()
        return true
    }

    func clear(_ action: ShortcutAction) {
        cancelRecording()
        if let old = registrations.removeValue(forKey: action) {
            UnregisterEventHotKey(old)
        }
        values.setShortcut(nil, for: action)
        reportConflicts()
    }

    func restoreDefault(_ action: ShortcutAction) {
        cancelRecording()
        _ = change(action, to: action.defaultShortcut)
    }

    func setLiveZoomScrollModifiers(_ modifiers: UInt32) {
        cancelRecording()
        values.liveZoomScrollModifiers = modifiers & Shortcut.validModifierMask
        warning = ""
    }

    func clearLiveZoomScrollModifiers() {
        setLiveZoomScrollModifiers(0)
    }

    func restoreDefaultLiveZoomScrollModifiers() {
        setLiveZoomScrollModifiers(Preferences.defaultLiveZoomScrollModifiers)
    }

    func beginRecordingScrollModifier() {
        if recordingScrollModifier {
            cancelRecording()
            return
        }
        stopMonitors()
        if recording != nil { recording = nil }
        recordingScrollModifier = true
        if heldModifiers != 0 { heldModifiers = 0 }
        peakScrollModifiers = 0
        warning = ""
        unregisterAll()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.recordingScrollModifier else { return event }
            if event.keyCode == UInt16(kVK_Escape) && Shortcut.carbonModifiers(from: event.modifierFlags) == 0 {
                self.cancelRecording()
                return nil
            }
            self.warning = "请直接按下至少一个辅助键（⌃、⌥、⇧ 或 ⌘），松开即完成设置。"
            return nil
        }
        flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            guard let self, self.recordingScrollModifier else { return event }
            self.handleRecordedScrollFlags(event.modifierFlags)
            return event
        }
        scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, self.recordingScrollModifier else { return event }
            let mods = Shortcut.carbonModifiers(from: event.modifierFlags)
            if mods != 0 {
                self.commitRecordedScrollModifiers(mods)
                return nil
            }
            return event
        }
    }

    func handleRecordedScrollFlags(_ flags: NSEvent.ModifierFlags) {
        guard recordingScrollModifier else { return }
        let mods = Shortcut.carbonModifiers(from: flags)
        if heldModifiers != mods { heldModifiers = mods }
        if mods != 0 {
            peakScrollModifiers |= mods
            warning = ""
        } else if peakScrollModifiers != 0 {
            commitRecordedScrollModifiers(peakScrollModifiers)
        }
    }

    private func commitRecordedScrollModifiers(_ mods: UInt32) {
        let valid = mods & Shortcut.validModifierMask
        guard valid != 0 else { return }
        stopMonitors()
        if recordingScrollModifier { recordingScrollModifier = false }
        if heldModifiers != 0 { heldModifiers = 0 }
        peakScrollModifiers = 0
        values.liveZoomScrollModifiers = valid
        warning = ""
        registerAll()
    }

    func beginRecording(_ action: ShortcutAction) {
        if recording == action {
            cancelRecording()
            return
        }
        stopMonitors()
        if recordingScrollModifier { recordingScrollModifier = false }
        recording = action
        if heldModifiers != 0 { heldModifiers = 0 }
        peakScrollModifiers = 0
        warning = ""
        // Pause global hotkeys while capturing so existing combos don't trigger.
        unregisterAll()
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.recording != nil else { return event }
            return self.handleRecordedKey(event) ? nil : event
        }
        flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            guard let self, self.recording != nil else { return event }
            let mods = Shortcut.carbonModifiers(from: event.modifierFlags)
            if self.heldModifiers != mods { self.heldModifiers = mods }
            return event
        }
    }

    @discardableResult
    func handleRecordedKey(_ event: NSEvent) -> Bool {
        guard let action = recording else { return false }
        let mods = Shortcut.carbonModifiers(from: event.modifierFlags)
        // Bare Esc cancels recording cleanly.
        if event.keyCode == UInt16(kVK_Escape) && mods == 0 {
            cancelRecording()
            return true
        }
        guard mods != 0 else {
            warning = "请至少按下一个修饰键（⌃、⌥、⇧ 或 ⌘）与按键的组合。"
            return true
        }
        guard let next = Shortcut.from(event: event) else {
            warning = "暂不支持该按键，请尝试字母、数字、功能键或常用符号。"
            return true
        }
        stopMonitors()
        if recording != nil { recording = nil }
        if heldModifiers != 0 { heldModifiers = 0 }
        // Re-register all existing hotkeys before applying so conflict checking is accurate.
        registerAll()
        _ = change(action, to: next)
        return true
    }

    func cancelRecording() {
        guard recording != nil || recordingScrollModifier else { return }
        stopMonitors()
        if recording != nil { recording = nil }
        if recordingScrollModifier { recordingScrollModifier = false }
        if heldModifiers != 0 { heldModifiers = 0 }
        peakScrollModifiers = 0
        warning = ""
        registerAll()
    }

    private func stopMonitors() {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor); self.keyMonitor = nil }
        if let flagsMonitor { NSEvent.removeMonitor(flagsMonitor); self.flagsMonitor = nil }
        if let scrollMonitor { NSEvent.removeMonitor(scrollMonitor); self.scrollMonitor = nil }
    }

    func reset() {
        cancelRecording()
        values = Preferences()
        registerAll()
    }
}

private struct HoverTip: Equatable {
    let id: String
    let text: String
    let frame: CGRect
}

private struct HoverTipLayout: Layout {
    let anchor: CGRect

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let tip = subviews.first else { return }
        let size = tip.sizeThatFits(.unspecified)
        let x = min(max(anchor.midX - size.width / 2, bounds.minX + 8), bounds.maxX - size.width - 8)
        let y = max(bounds.minY + 6, anchor.minY - size.height - 6)
        tip.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
    }
}

private struct CircleIconButtonStyle: ButtonStyle {
    let disabled: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(!disabled && configuration.isPressed ? 0.72 : 1)
    }
}

// Use the property wrapper explicitly. Command Line Tools may omit the SwiftUI State macro plugin.
private typealias LocalState<Value> = SwiftUI.State<Value>

private struct CircleIconButton: View {
    @Binding var hoverTip: HoverTip?
    let id: String
    let symbol: String
    let help: String
    let disabled: Bool
    let action: () -> Void
    @LocalState private var hovered = false

    var body: some View {
        GeometryReader { proxy in
            Button {
                guard !disabled else { return }
                action()
            } label: {
                Image(systemName: symbol)
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(Color.primary.opacity(disabled ? 0.32 : (hovered ? 1.0 : 0.88)))
                    .frame(width: 16, height: 16)
                    .background(
                        Circle()
                            .fill(Color.primary.opacity(disabled ? 0.08 : (hovered ? 0.28 : 0.18)))
                            .shadow(color: .black.opacity(0.35), radius: 0.8, x: 0, y: 0.6)
                    )
                    .overlay(
                        Circle().stroke(
                            LinearGradient(
                                colors: [Color.white.opacity(disabled ? 0.08 : 0.24), .clear],
                                startPoint: .top, endPoint: .bottom
                            ),
                            lineWidth: 0.6
                        )
                    )
                    .contentShape(Circle())
            }
            .buttonStyle(CircleIconButtonStyle(disabled: disabled))
            .onHover { isHovering in
                hovered = isHovering
                if isHovering {
                    hoverTip = HoverTip(id: id, text: help, frame: proxy.frame(in: .named("settingsRoot")))
                } else if hoverTip?.id == id {
                    hoverTip = nil
                }
            }
            .accessibilityLabel(help)
        }
        .frame(width: 16, height: 16)
    }
}

private struct HoverTipOverlay: View {
    @Binding var hoverTip: HoverTip?

    var body: some View {
        if let tip = hoverTip {
            HoverTipLayout(anchor: tip.frame) {
                Text(tip.text)
                    .font(.system(size: 11))
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(.regularMaterial)
                            .shadow(color: .black.opacity(0.28), radius: 4, y: 2)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(.primary.opacity(0.14), lineWidth: 0.5)
                    )
            }
            .allowsHitTesting(false)
        }
    }
}

private struct ShortcutSection: View {
    let settings: Settings
    let shortcuts: [String: Shortcut]
    let disabled: Bool
    let scrollMods: UInt32
    let heldModifiers: UInt32
    let recording: ShortcutAction?
    let recordingScrollModifier: Bool
    let warning: String
    @Binding var hoverTip: HoverTip?
    @LocalState private var showingScrollZoomHelp = false

    private var shortcutBadgeWidth: CGFloat {
        let counts = shortcuts.values.lazy.map { ($0.modifiers & Shortcut.validModifierMask).nonzeroBitCount + 1 }
        let held = heldModifiers.nonzeroBitCount + (recording == nil ? 0 : 1)
        let longest = max(counts.max() ?? 0, held, scrollMods.nonzeroBitCount)
        return 98 + CGFloat(max(0, longest - 3)) * 20
    }

    private func shortcutBadge(modifiers: UInt32, keyCode: UInt32? = nil,
                               recording: Bool, modifiersOnly: Bool = false) -> some View {
        let flags = recording ? heldModifiers : modifiers
        let modifierKeys = Shortcut.modifierSymbols(flags).map(String.init)
        let keys = modifierKeys + (recording ? [] : keyCode.map { [Shortcut.keyNames[$0] ?? "?"] } ?? [])
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        let field = RoundedRectangle(cornerRadius: 6)
        return HStack(spacing: 3) {
            if keys.isEmpty {
                Text(recording ? (modifiersOnly ? "请按辅助键…" : "请按组合键…") : "未设置")
                    .foregroundStyle(recording ? Color.accentColor : .secondary)
            } else {
                ForEach(keys.indices, id: \.self) { index in
                    if index > 0 && index == modifierKeys.count {
                        Text("+").font(.system(size: 9)).foregroundStyle(.secondary)
                    }
                    Text(keys[index])
                        .font(.system(size: 11, weight: .medium))
                        .padding(.horizontal, 2)
                        .frame(minWidth: 16, minHeight: 16)
                        .background(shape.fill(.primary.opacity(0.03)))
                        .overlay(shape.strokeBorder(.primary.opacity(0.05), lineWidth: 0.5))
                        .shadow(color: .black.opacity(0.06), radius: 0.4, y: 0.5)
                }
                if recording && !modifiersOnly { Text("…") }
            }
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(recording ? Color.accentColor : .primary)
        .opacity(!recording && disabled ? 0.55 : 1)
        .fixedSize()
        .frame(width: shortcutBadgeWidth, height: 23)
        .background(field.fill(recording ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.12)))
        .overlay(field.strokeBorder(recording ? Color.accentColor : Color.clear, lineWidth: 1.5))
        .accessibilityElement(children: .combine)
    }

    var body: some View {
        Section("全局快捷键") {
            Toggle("禁用全局快捷键", isOn: Binding(
                get: { settings.values.shortcutsDisabled },
                set: { settings.setShortcutsDisabled($0) }
            ))
            ForEach(ShortcutAction.allCases) { action in
                let isRecording = recording == action
                let current = shortcuts[action.rawValue]
                LabeledContent {
                    HStack(spacing: 6) {
                        shortcutBadge(modifiers: current?.modifiers ?? 0, keyCode: current?.keyCode, recording: isRecording)
                        Button(isRecording ? "取消" : "设置") {
                            settings.beginRecording(action)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .tint(isRecording ? .accentColor : nil)
                        HStack(spacing: 6) {
                            CircleIconButton(hoverTip: $hoverTip, id: "\(action.rawValue)-clear", symbol: "xmark", help: "清除", disabled: current == nil) {
                                settings.clear(action)
                            }
                            CircleIconButton(hoverTip: $hoverTip, id: "\(action.rawValue)-reset", symbol: "arrow.counterclockwise", help: "恢复默认", disabled: current == action.defaultShortcut) {
                                settings.restoreDefault(action)
                            }
                        }
                        .padding(.leading, 8)
                    }
                } label: {
                    Label {
                        Text(action.title)
                    } icon: {
                        Image(systemName: action.icon)
                            .font(action == .togglePins ? .system(size: 10) : .body)
                            .frame(width: 16)
                    }
                }
            }
            let isRecScroll = recordingScrollModifier
            LabeledContent {
                HStack(spacing: 6) {
                    shortcutBadge(modifiers: scrollMods, recording: isRecScroll, modifiersOnly: true)
                    Button(isRecScroll ? "取消" : "设置") {
                        settings.beginRecordingScrollModifier()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(isRecScroll ? .accentColor : nil)
                    HStack(spacing: 6) {
                        CircleIconButton(hoverTip: $hoverTip, id: "scroll-clear", symbol: "xmark", help: "清除", disabled: scrollMods == 0) {
                            settings.clearLiveZoomScrollModifiers()
                        }
                        CircleIconButton(hoverTip: $hoverTip, id: "scroll-reset", symbol: "arrow.counterclockwise", help: "恢复默认", disabled: scrollMods == Preferences.defaultLiveZoomScrollModifiers) {
                            settings.restoreDefaultLiveZoomScrollModifiers()
                        }
                    }
                    .padding(.leading, 8)
                }
            } label: {
                HStack(spacing: 5) {
                    Label("实时缩放倍率", systemImage: "computermouse")
                    Button {
                        showingScrollZoomHelp.toggle()
                    } label: {
                        Image(systemName: "questionmark.circle")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help("说明")
                    .accessibilityLabel("实时缩放倍率说明")
                    .popover(isPresented: $showingScrollZoomHelp, arrowEdge: .bottom) {
                        Text("仅需辅助键，按住 + 滚轮/触控板调倍率")
                            .font(.system(size: 12))
                            .fixedSize()
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                    }
                }
            }
            if recording != nil {
                Text("请按下至少一个修饰键（⌃ ⌥ ⇧ ⌘）加按键的组合，按 Esc 取消。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else if recordingScrollModifier {
                Text("请按下至少一个辅助键（⌃ ⌥ ⇧ ⌘）后松开（或直接滚动滚轮），按 Esc 取消。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if !warning.isEmpty {
                Label(warning, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
        }
    }
}

private struct AnnotationSection: View {
    @Binding var values: Preferences
    @LocalState private var showingColors = false

    var body: some View {
        Section("缩放与批注") {
            LabeledContent("初始倍率") {
                Slider(value: $values.zoom, in: 1...12, step: 0.5).frame(width: 190)
                Text(String(format: "%.1f×", values.zoom)).monospacedDigit().frame(width: 54, alignment: .trailing)
            }
            Picker("默认工具", selection: $values.tool) {
                ForEach(Tool.allCases, id: \.self) { t in
                    Label(t.title, systemImage: t.icon).tag(t.rawValue)
                }
            }
            LabeledContent("批注颜色") {
                Button { showingColors.toggle() } label: {
                    HStack(spacing: 6) {
                        Circle().fill(Color(nsColor: Preferences.colors[values.color]))
                            .overlay(Circle().stroke(.gray.opacity(0.4))).frame(width: 16, height: 16)
                        Text(Preferences.names[values.color])
                        Image(systemName: "chevron.down").font(.caption)
                    }
                }.popover(isPresented: $showingColors) {
                    HStack(spacing: 10) {
                        ForEach(Preferences.colors.indices, id: \.self) { i in
                            Button { values.color = i; showingColors = false } label: {
                                Circle().fill(Color(nsColor: Preferences.colors[i]))
                                    .overlay(Circle().stroke(.black.opacity(0.14)))
                                    .frame(width: 20, height: 20)
                                    .padding(3)
                                    .overlay(Circle().stroke(values.color == i ? Color.accentColor : .clear, lineWidth: 2))
                            }.buttonStyle(.plain).help(Preferences.names[i])
                            .accessibilityLabel(Preferences.names[i])
                            .accessibilityValue(values.color == i ? "已选中" : "")
                        }
                    }.padding(10)
                }
            }
            LabeledContent("线条粗细") {
                Slider(value: $values.width, in: 1...10, step: 1).frame(width: 190)
                Text("\(Int(values.width)) pt").monospacedDigit().frame(width: 54, alignment: .trailing)
            }
        }
    }
}

struct SettingsView: View {
    @ObservedObject var settings: Settings
    var close: () -> Void
    @LocalState private var hoverTip: HoverTip?

    var body: some View {
        Form {
            ShortcutSection(settings: settings, shortcuts: settings.values.shortcuts,
                            disabled: settings.values.shortcutsDisabled,
                            scrollMods: settings.values.liveZoomScrollModifiers,
                            heldModifiers: settings.heldModifiers, recording: settings.recording,
                            recordingScrollModifier: settings.recordingScrollModifier,
                            warning: settings.warning, hoverTip: $hoverTip)
            AnnotationSection(values: $settings.values)
            HStack {
                Button("恢复默认设置") { settings.reset() }
                Spacer()
                Text("更改自动保存").font(.callout).foregroundStyle(.secondary)
                Button("完成") {
                    settings.cancelRecording()
                    close()
                }.keyboardShortcut(.defaultAction)
            }.buttonStyle(.bordered)
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 680)
        .coordinateSpace(name: "settingsRoot")
        .overlay { HoverTipOverlay(hoverTip: $hoverTip) }
    }
}

@MainActor
final class SettingsPanel: NSObject, NSWindowDelegate {
    private let settings: Settings
    private var window: NSWindow?
    private var lastOrigin: CGPoint?

    init(_ settings: Settings) { self.settings = settings }

    func windowForDisplay() -> NSWindow {
        if let window { return window }
        let panel = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 680),
                             styleMask: [.titled, .closable, .miniaturizable], backing: .buffered, defer: false)
        panel.title = "ZoomPin 设置"
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.contentView = NSHostingView(rootView: SettingsView(settings: settings) { [weak panel] in panel?.close() })
        if let lastOrigin, NSScreen.screens.contains(where: { $0.visibleFrame.contains(lastOrigin) }) {
            panel.setFrameOrigin(lastOrigin)
        } else {
            panel.center()
        }
        window = panel
        return panel
    }

    func windowWillClose(_ notification: Notification) {
        guard let panel = notification.object as? NSWindow, panel === window else { return }
        lastOrigin = panel.frame.origin
        settings.cancelRecording()
        window = nil
    }
}
