import Cocoa
import ApplicationServices
import ServiceManagement

// 单例，供 C 回调访问状态
final class ScrollFlip {
    static let shared = ScrollFlip()
    var enabled = true
    var eventTap: CFMachPort?
}

// 合成事件标记：投递的副本会再次经过事件 tap，靠这个标记识别并放行
private let kSyntheticMarker: Int64 = 0x5C011F11

// CGEventTap 回调必须是 C 约定函数
private func scrollCallback(
    proxy: CGEventTapProxy,
    type: CGEventType,
    event: CGEvent,
    refcon: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    // 系统可能因超时等原因禁用 tap，需要重新启用
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let tap = ScrollFlip.shared.eventTap {
            CGEvent.tapEnable(tap: tap, enable: true)
        }
        return Unmanaged.passRetained(event)
    }

    guard type == .scrollWheel else {
        return Unmanaged.passUnretained(event)
    }

    // 我们自己投递的合成事件，直接放行，避免死循环
    if event.getIntegerValueField(.eventSourceUserData) == kSyntheticMarker {
        return Unmanaged.passUnretained(event)
    }

    // scrollWheelEventIsContinuous == 1：触控板 / Magic Mouse 的平滑滚动，不动它
    // == 0：传统鼠标滚轮的离散滚动，反转方向
    let isContinuous = event.getIntegerValueField(.scrollWheelEventIsContinuous)
    guard isContinuous == 0 && ScrollFlip.shared.enabled else {
        return Unmanaged.passUnretained(event)
    }

    // macOS 26 起，直接修改事件无法送达 App；必须吞掉原事件并投递反向副本
    guard let copy = event.copy() else {
        return Unmanaged.passUnretained(event)
    }
    let d1 = event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
    copy.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: -d1)
    let p1 = event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)
    copy.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: -p1)
    let f1 = event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
    copy.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: -f1)
    copy.setIntegerValueField(.eventSourceUserData, value: kSyntheticMarker)
    copy.post(tap: .cghidEventTap)
    return nil // 吞掉原事件
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var toggleItem: NSMenuItem!
    private var loginItem: NSMenuItem!
    private var permissionTimer: Timer?
    private var didShowPermissionAlert = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenuBar()
        showWelcomeIfNeeded()
        tryStartTap()

        // 若权限尚未授予，tap 会创建失败；静默重试直到成功，不反复弹窗
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            if ScrollFlip.shared.eventTap == nil {
                self.tryStartTap()
            } else {
                self.permissionTimer?.invalidate()
                self.permissionTimer = nil
            }
        }
    }

    private func showWelcomeIfNeeded() {
        let key = "hasShownWelcome"
        guard !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)

        let alert = NSAlert()
        alert.messageText = "欢迎使用 ScrollFlip ⇅"
        alert.informativeText = "在系统设置里打开「触控板 → 自然滚动」后：\n· 触控板保持自然滚动\n· 鼠标滚轮方向自动反转，符合直觉\n\nApp 常驻菜单栏，点 ⇅ 图标可以随时开关。"
        alert.addButton(withTitle: "开始使用")
        alert.runModal()
    }

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "⇅"

        let menu = NSMenu()
        toggleItem = NSMenuItem(title: "反转鼠标滚轮", action: #selector(toggle), keyEquivalent: "")
        toggleItem.target = self
        toggleItem.state = .on
        menu.addItem(toggleItem)

        loginItem = NSMenuItem(title: "开机自启", action: #selector(toggleLoginItem), keyEquivalent: "")
        loginItem.target = self
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(loginItem)
        menu.addItem(.separator())

        let permission = NSMenuItem(title: "权限设置…", action: #selector(openPermissionSettings), keyEquivalent: "")
        permission.target = self
        menu.addItem(permission)
        menu.addItem(.separator())

        let quit = NSMenuItem(title: "退出", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        statusItem.menu = menu
    }

    private func tryStartTap() {
        guard ScrollFlip.shared.eventTap == nil else { return }

        let mask = (1 << CGEventType.scrollWheel.rawValue)
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(mask),
            callback: scrollCallback,
            userInfo: nil
        ) else {
            // 通常是还没授予权限；每次运行只弹一次提示，
            // 之后靠定时器静默重试，授权后自动生效
            guard !didShowPermissionAlert else { return }
            didShowPermissionAlert = true
            let alert = NSAlert()
            alert.messageText = "需要授权才能工作"
            alert.informativeText = "请在 系统设置 → 隐私与安全性 中，把 ScrollFlip 加入并打开这两个开关：\n· 输入监控\n· 辅助功能\n\n授权后无需重启，会自动生效。"
            alert.addButton(withTitle: "打开系统设置")
            alert.addButton(withTitle: "知道了")
            if alert.runModal() == .alertFirstButtonReturn {
                openPermissionSettings()
            }
            return
        }

        ScrollFlip.shared.eventTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        statusItem.button?.title = "⇅"
    }

    @objc private func toggle() {
        ScrollFlip.shared.enabled.toggle()
        toggleItem.state = ScrollFlip.shared.enabled ? .on : .off
        statusItem.button?.title = ScrollFlip.shared.enabled ? "⇅" : "·"
    }

    @objc private func toggleLoginItem() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "开机自启设置失败"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func openPermissionSettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent")!)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // 不显示 Dock 图标，纯菜单栏应用
app.run()
