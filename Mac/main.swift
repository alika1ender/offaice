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
    appMenu.addItem(withTitle: "Sohbetler", action: #selector(chats), keyEquivalent: "j")
    appMenu.addItem(withTitle: "Ekip sohbeti", action: #selector(groupChat), keyEquivalent: "")
    appMenu.addItem(withTitle: "Ajan oluştur…", action: #selector(newAgent), keyEquivalent: "n")
    appMenu.addItem(withTitle: "Takım kur…", action: #selector(newTeam), keyEquivalent: "N")
    appMenu.addItem(withTitle: "Kullanım raporu", action: #selector(report), keyEquivalent: "r")
    appMenu.addItem(withTitle: "Bekleyene git", action: #selector(nextWaiting), keyEquivalent: "")
    appMenu.addItem(withTitle: "Ayarlar…", action: #selector(settings), keyEquivalent: ",")
    appMenu.addItem(.separator())
    appMenu.addItem(
      withTitle: "offaice’i gizle", action: #selector(NSApplication.hide(_:)),
      keyEquivalent: "h")
    appMenu.addItem(
      withTitle: "offaice’ten çık", action: #selector(NSApplication.terminate(_:)),
      keyEquivalent: "q")
    let bar = NSMenu()
    bar.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = appMenu
    let edit = NSMenu(title: "Düzen")
    edit.addItem(withTitle: "Yapıştır", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    edit.addItem(withTitle: "Kes", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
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
      systemSymbolName: "desktopcomputer", accessibilityDescription: "offaice")
    tray.button?.imagePosition = .imageLeading
    let menu = NSMenu()
    menu.addItem(withTitle: "Ofisi aç", action: #selector(showOffice), keyEquivalent: "")
    menu.addItem(withTitle: "Mini mod", action: #selector(toggleMini), keyEquivalent: "")
    menu.addItem(withTitle: "Sohbetler", action: #selector(chats), keyEquivalent: "")
    menu.addItem(withTitle: "Ekip sohbeti", action: #selector(groupChat), keyEquivalent: "")
    menu.addItem(withTitle: "Ajan oluştur…", action: #selector(newAgent), keyEquivalent: "")
    menu.addItem(withTitle: "Takım kur…", action: #selector(newTeam), keyEquivalent: "")
    menu.addItem(withTitle: "Kullanım raporu", action: #selector(report), keyEquivalent: "")
    menu.addItem(withTitle: "Bekleyene git  ⌃⌥⌘O", action: #selector(nextWaiting), keyEquivalent: "")
    menu.addItem(withTitle: "Ayarlar…", action: #selector(settings), keyEquivalent: "")
    menu.addItem(.separator())
    menu.addItem(
      withTitle: "Çık", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
    tray.menu = menu
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1160, height: 700),
      styleMask: [.titled, .resizable, .closable, .miniaturizable], backing: .buffered, defer: false
    )
    window.title = "offaice"
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    office.applyTheme = { [weak self] in
      guard let self else { return }
      self.window.appearance = NSAppearance(named: self.office.dark ? .darkAqua : .aqua)
      Chats.shared.window?.appearance = self.window.appearance
      self.window.backgroundColor = NSColor(hex: self.office.dark ? 0x202120 : 0xf1f0eb)
    }
    office.applyTheme?()
    office.scene.dark = office.dark
    office.scene.namesVisible = office.showNames
    window.isReleasedWhenClosed = false
    window.delegate = self
    let host = NSHostingView(rootView: OfficeView(office: office))
    host.sizingOptions = []
    window.contentView = host
    window.contentMinSize = NSSize(width: 800, height: 470)
    window.setContentSize(NSSize(width: 1160, height: 700))
    window.center()
    office.scene.onClick = { [weak self] id in
      self?.office.activateAgent(id)
    }
    office.showWindow = { [weak self] in self?.showOffice() }
    office.toggleWindow = { [weak self] in self?.toggleMini() }
    office.updateMenu = { [weak self] in
      guard let self else { return }
      let count = self.office.demo ? self.office.pendingOwners.count : self.office.waiting
      self.tray.button?.title = count == 0 ? "" : " \(count)"
    }
    UNUserNotificationCenter.current().delegate = self
    showOffice()
    #if TESTING
      testNative(self)
    #else
      Chats.shared.syncRoster()
      office_start(receiveCore)
      Ledger.shared.start()
      Hotkey.install()
    #endif
  }
  @objc func showOffice() {
    NSApp.activate(ignoringOtherApps: true)
    window.deminiaturize(nil)
    window.makeKeyAndOrderFront(nil)
    office.scene.wake()
  }
  @objc func chats() { Chats.shared.show() }
  @objc func groupChat() { Chats.shared.show(Chats.group) }
  @objc func newTeam() { Chats.shared.newTeam() }
  @objc func newAgent() {
    Chats.shared.addAgent()
  }
  func applicationWillTerminate(_ notification: Notification) { Chats.shared.stop() }
  @objc func settings() { open(.settings) }
  @objc func report() { open(.report) }
  @objc func nextWaiting() { office.nextWaiting() }
  private func open(_ sheet: Sheet) {
    showOffice()
    if office.mini { toggleMini() }
    office.sheet = sheet
  }
  private var pendingMiniToggle = false
  func windowDidExitFullScreen(_ notification: Notification) {
    guard pendingMiniToggle else { return }
    pendingMiniToggle = false
    toggleMini()
  }
  func windowDidFailToExitFullScreen(_ window: NSWindow) {
    pendingMiniToggle = false
  }
  @objc func toggleMini() {
    guard office.sheet == nil, !pendingMiniToggle else { return }
    showOffice()
    if window.styleMask.contains(.fullScreen) {
      pendingMiniToggle = true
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
      if self.office.real.contains(where: { $0.id == id }) { self.office.teamOnly = false }
      self.office.choose(id)
      _ = Approvals.shared.show(id)
      completionHandler()
    }
  }
}
let application = NSApplication.shared
let delegate = AppDelegate()
application.setActivationPolicy(.regular)
application.delegate = delegate
application.run()
