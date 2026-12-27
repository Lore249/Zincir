import AppKit
import SwiftUI

final class Uygulama: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate {
    private let depo = Depo()
    private lazy var animsatici = Animsatici(depo: depo)
    private var cubuk: NSStatusItem!
    private var pencere: NSWindow?

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.mainMenu = anaMenu()

        cubuk = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        cubuk.button?.image = NSImage(systemSymbolName: "link", accessibilityDescription: "Zincir")
        cubuk.button?.imagePosition = .imageLeading
        let m = NSMenu()
        m.delegate = self
        cubuk.menu = m

        depo.degisti = { [weak self] in
            self?.cubuguYenile()
            self?.animsatici.yakindaEsitle(0.8)
        }
        cubuguYenile()
        animsatici.basla()

        // Sayaç yok: yalnızca gün değişince, Mac uyanınca ya da Anımsatıcılar değişince çalışır.
        NotificationCenter.default.addObserver(forName: .NSCalendarDayChanged, object: nil, queue: .main) { [weak self] _ in
            self?.uyandi(1)
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.uyandi(5)
        }

        // Mac açılışında kendiliğinden başladıysa pencere açma, menü çubuğunda bekle.
        let olay = NSAppleEventManager.shared().currentAppleEvent
        let giriste = olay?.eventID == AEEventID(kAEOpenApplication)
            && olay?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
        if !giriste { pencereAc() }
    }

    private func uyandi(_ gecikme: Double) {
        depo.gunuYenile()
        animsatici.yakindaEsitle(gecikme)
    }

    func applicationShouldHandleReopen(_ s: NSApplication, hasVisibleWindows v: Bool) -> Bool {
        pencereAc()
        return true
    }

    // MARK: Pencere (kapanınca bellekten atılır)

    @objc func pencereAc() {
        depo.gunuYenile()
        if pencere == nil {
            let ekran = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 800)
            let w = NSWindow(contentRect: ekran,
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: true)
            w.title = "Zincir"
            w.isReleasedWhenClosed = false
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isMovableByWindowBackground = true
            w.appearance = NSAppearance(named: .darkAqua)
            w.collectionBehavior = [.fullScreenPrimary]
            let icerik = NSHostingController(rootView: AnaGorunum(depo: depo, animsatici: animsatici))
            icerik.sizingOptions = []
            w.contentViewController = icerik
            w.minSize = NSSize(width: 980, height: 660)
            w.setFrame(ekran, display: false)       // ilk açılışta ekranı doldurur
            w.setFrameAutosaveName("genis")         // sonra bırakılan boyutu hatırlar
            w.delegate = self
            pencere = w
        }
        NSApp.setActivationPolicy(.regular)
        pencere?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        // En son tam ekran kapatıldıysa yine tam ekran açılır.
        if UserDefaults.standard.bool(forKey: "tamEkran"), let w = pencere, !w.styleMask.contains(.fullScreen) {
            w.toggleFullScreen(nil)
        }
    }

    func windowWillClose(_ n: Notification) {
        guard let w = n.object as? NSWindow, w === pencere else { return }
        pencere = nil
        DispatchQueue.main.async {
            w.contentViewController = nil
            NSApp.setActivationPolicy(.accessory)
        }
    }

    func windowDidEnterFullScreen(_ n: Notification) { UserDefaults.standard.set(true, forKey: "tamEkran") }
    func windowDidExitFullScreen(_ n: Notification) {
        // Pencere kapanırken de çağrılabilir; tercihi yalnızca kullanıcı çıkınca değiştir.
        if pencere != nil { UserDefaults.standard.set(false, forKey: "tamEkran") }
    }

    // MARK: Menü çubuğu

    private func cubuguYenile() {
        let k = depo.kalan
        cubuk.button?.title = k > 0 ? " \(k)" : ""
    }

    func menuNeedsUpdate(_ m: NSMenu) {
        guard m === cubuk.menu else { return }
        depo.gunuYenile()
        m.removeAllItems()
        for a in depo.liste {
            let o = depo.ozet(a)
            let i = NSMenuItem(title: "\(a.ad)  (\(o.zincir) gün)", action: #selector(menudenIsaretle(_:)), keyEquivalent: "")
            i.target = self
            i.representedObject = a.id
            i.state = o.durumlar.last == .yapildi ? .on : .off
            m.addItem(i)
        }
        if !depo.liste.isEmpty { m.addItem(.separator()) }
        let ac = NSMenuItem(title: "Zincir'i aç", action: #selector(pencereAc), keyEquivalent: "")
        ac.target = self
        m.addItem(ac)
        m.addItem(NSMenuItem(title: "Çık", action: #selector(NSApplication.terminate(_:)), keyEquivalent: ""))
    }

    @objc private func menudenIsaretle(_ i: NSMenuItem) {
        if let id = i.representedObject as? String { depo.degistir(id, depo.bugun) }
    }

    /// Kopyala, yapıştır, kapat gibi klavye kısayolları için.
    private func anaMenu() -> NSMenu {
        let ana = NSMenu()
        func alt(_ ad: String, _ ogeler: [(String, Selector, String)]) {
            let m = NSMenu(title: ad)
            for o in ogeler { m.addItem(NSMenuItem(title: o.0, action: o.1, keyEquivalent: o.2)) }
            let i = NSMenuItem(title: ad, action: nil, keyEquivalent: "")
            i.submenu = m
            ana.addItem(i)
        }
        alt("Zincir", [("Pencereyi kapat", #selector(NSWindow.performClose(_:)), "w"),
                       ("Zincir'den çık", #selector(NSApplication.terminate(_:)), "q")])
        let gor = NSMenu(title: "Görünüm")
        let tam = NSMenuItem(title: "Tam ekran", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        tam.keyEquivalentModifierMask = [.command, .control]
        gor.addItem(tam)
        let gorOge = NSMenuItem(title: "Görünüm", action: nil, keyEquivalent: "")
        gorOge.submenu = gor
        ana.addItem(gorOge)
        alt("Düzen", [("Geri al", Selector(("undo:")), "z"),
                      ("Kes", #selector(NSText.cut(_:)), "x"),
                      ("Kopyala", #selector(NSText.copy(_:)), "c"),
                      ("Yapıştır", #selector(NSText.paste(_:)), "v"),
                      ("Tümünü seç", #selector(NSText.selectAll(_:)), "a")])
        return ana
    }
}

let uygulama = NSApplication.shared
if let i = CommandLine.arguments.firstIndex(of: "--onizleme"), i + 1 < CommandLine.arguments.count {
    let klasor = URL(fileURLWithPath: CommandLine.arguments[i + 1], isDirectory: true)
    MainActor.assumeIsolated { onizlemeCiz(klasor) }
    exit(0)
}
let temsilci = Uygulama()
uygulama.delegate = temsilci
uygulama.run()
