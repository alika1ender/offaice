import SpriteKit
import SwiftUI
import UserNotifications

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate,
  UNUserNotificationCenterDelegate
{
  let office = Office.shared
  var window: NSWindow!
  var tray: NSStatusItem!
  var regularFrame: NSRect?
  func applicationDidFinishLaunching(_ notification: Notification) {
    let appMenu = NSMenu()
    appMenu.addItem(withTitle: "Ofisi aç", action: #selector(showOffice), keyEquivalent: "0")
    appMenu.addItem(withTitle: "Ayarlar…", action: #selector(settings), keyEquivalent: ",")
    appMenu.addItem(.separator())
    appMenu.addItem(
      withTitle: "Pixel Office’i gizle", action: #selector(NSApplication.hide(_:)),
      keyEquivalent: "h")
    appMenu.addItem(
      withTitle: "Pixel Office’ten çık", action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
    let bar = NSMenu()
    bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = appMenu
    let edit = NSMenu(title: "Düzen")
    edit.addItem(withTitle: "Kopyala", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    edit.addItem(
      withTitle: "Tümünü seç", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = edit
    let win = NSMenu(title: "Pencere")
    win.addItem(
      withTitle: "Simge durumuna küçült", action: #selector(NSWindow.performMiniaturize(_:)),
      keyEquivalent: "m")
    win.addItem(
      withTitle: "Kapat", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = win
    NSApp.mainMenu = bar
    tray = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    tray.button?.image = NSImage(
      systemSymbolName: "desktopcomputer", accessibilityDescription: "Pixel Office")
    tray.button?.imagePosition = .imageLeading
    let menu = NSMenu()
    menu.addItem(withTitle: "Ofisi aç", action: #selector(showOffice), keyEquivalent: "")
    menu.addItem(withTitle: "Mini mod", action: #selector(toggleMini), keyEquivalent: "")
    menu.addItem(withTitle: "Ayarlar…", action: #selector(settings), keyEquivalent: "")
    menu.addItem(.separator())
    menu.addItem(
      withTitle: "Çık", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
    tray.menu = menu
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1160, height: 700),
      styleMask: [.titled, .resizable, .closable, .miniaturizable], backing: .buffered, defer: false
    )
    window.title = "Pixel Office"
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    office.applyTheme = { [weak self] in
      guard let self else { return }
      self.window.appearance = NSAppearance(named: self.office.dark ? .darkAqua : .aqua)
      self.window.backgroundColor = NSColor(hex: self.office.dark ? 0x202120 : 0xf1f0eb)
    }
    office.applyTheme?()
    window.isReleasedWhenClosed = false
    window.delegate = self
    let host = NSHostingView(rootView: OfficeView(office: office))
    host.sizingOptions = []
    window.contentView = host
    window.contentMinSize = NSSize(width: 800, height: 470)
    window.setContentSize(NSSize(width: 1160, height: 700))
    window.center()
    office.scene.onClick = { [weak self] id in self?.office.choose(id) }
    office.toggleWindow = { [weak self] in self?.toggleMini() }
    office.updateMenu = { [weak self] in
      guard let self else { return }
      let count = self.office.real.filter { $0.status == "waiting" }.count
      self.tray.button?.title = count == 0 ? "" : " \(count)"
    }
    UNUserNotificationCenter.current().delegate = self
    showOffice()
    #if TESTING
      testNative(self)
    #else
      office_start(receiveCore)
    #endif
  }
  @objc func showOffice() {
    NSApp.activate(ignoringOtherApps: true)
    window.deminiaturize(nil)
    window.makeKeyAndOrderFront(nil)
    office.scene.wake()
  }
  @objc func settings() {
    showOffice()
    if office.mini { toggleMini() }
    office.sheet = .settings
  }
  @objc func toggleMini() {
    guard office.sheet == nil else { return }
    showOffice()
    if window.styleMask.contains(.fullScreen) {
      window.toggleFullScreen(nil)
      return
    }
    let screen = window.screen?.visibleFrame ?? window.frame
    if !office.mini { regularFrame = window.frame }
    office.mini.toggle()
    window.level = office.mini ? .floating : .normal
    window.contentMinSize =
      office.mini ? NSSize(width: 384, height: 285) : NSSize(width: 800, height: 470)
    var target = regularFrame ?? window.frame
    if office.mini {
      let size = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: 408, height: 300)).size
      target = NSRect(
        x: target.maxX - size.width, y: target.maxY - size.height, width: size.width,
        height: size.height)
    }
    target.origin.x = max(screen.minX, min(target.minX, screen.maxX - target.width))
    target.origin.y = max(screen.minY, min(target.minY, screen.maxY - target.height))
    window.setFrame(target, display: true, animate: false)
    office.scene.wake()
    tray.menu?.items[1].title = office.mini ? "Genişlet" : "Mini mod"
  }
  func windowShouldClose(_ sender: NSWindow) -> Bool {
    sender.orderOut(nil)
    return false
  }
  func windowDidResize(_ notification: Notification) { office.scene.wake() }
  func windowDidChangeOcclusionState(_ notification: Notification) { office.scene.wake() }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    showOffice()
    return true
  }
  func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .sound])
  }
  func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let id = response.notification.request.identifier
    DispatchQueue.main.async {
      self.office.sheet = nil
      if self.office.demo { self.office.toggleDemo() }
      self.showOffice()
      self.office.choose(id)
      completionHandler()
    }
  }
}
let application = NSApplication.shared
let delegate = AppDelegate()
application.setActivationPolicy(.regular)
application.delegate = delegate
application.run()
