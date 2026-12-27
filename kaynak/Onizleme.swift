import SwiftUI

/// Kurulum denetimi: örnek verilerle arayüzü PNG'ye çizer. Gerçek verilere dokunmaz.
@MainActor
func onizlemeCiz(_ hedef: URL) {
    let fm = FileManager.default
    let gecici = fm.temporaryDirectory.appendingPathComponent("zincir-\(UUID().uuidString)", isDirectory: true)
    try? fm.createDirectory(at: gecici, withIntermediateDirectories: true)
    try? fm.createDirectory(at: hedef, withIntermediateDirectories: true)
    defer { try? fm.removeItem(at: gecici) }

    let bugun = Takvim.gun(Date()), bas = Takvim.pazartesi(bugun) - 287
    func ornek(_ ad: String, _ n: Int, _ renk: Int, _ yap: (Gun) -> Bool) -> Aliskanlik {
        var a = Aliskanlik(ad: ad, hedef: n, dakika: 1260, renk: renk, bugun: bas)
        a.yapilan = Set((bas...bugun).filter(yap))
        return a
    }
    var l = [
        ornek("20 sayfa kitap oku", 4, 0) { [0, 1, 3, 4, 6].contains(Takvim.haftaIci($0)) },
        ornek("İngilizce çalış", 7, 1) { $0 != bugun && $0 != bugun - 20 && !(bugun - 150 ..< bugun - 120).contains($0) && $0 % 31 != 0 },
        ornek("Spor", 3, 2) { [0, 2, 5].contains(Takvim.haftaIci($0)) && ($0 / 21) % 3 != 0 },
    ]
    l[0].dakika2 = 12 * 60
    l[0].tehlikede = true
    try? JSONEncoder().encode(l).write(to: gecici.appendingPathComponent("zincir.json"))
    let depo = Depo(klasor: gecici)
    let an = Animsatici(depo: depo)

    func ciz<V: View>(_ v: V, _ boy: NSSize, koyu: Bool, _ ad: String) {
        let w = NSWindow(contentRect: NSRect(origin: NSPoint(x: -4000, y: -4000), size: boy),
                         styleMask: [.borderless], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        w.appearance = NSAppearance(named: koyu ? .darkAqua : .aqua)
        let h = NSHostingView(rootView: v)
        h.frame = NSRect(origin: .zero, size: boy)
        w.contentView = h
        w.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        if let r = h.bitmapImageRepForCachingDisplay(in: h.bounds) {
            h.cacheDisplay(in: h.bounds, to: r)
            try? r.representation(using: .png, properties: [:])?.write(to: hedef.appendingPathComponent(ad))
        }
        w.close()
    }
    let kitap = depo.liste[0].id, ingilizce = depo.liste[1].id
    ciz(AnaGorunum(depo: depo, animsatici: an, secili: kitap), NSSize(width: 1512, height: 944), koyu: true, "genis.png")
    ciz(AnaGorunum(depo: depo, animsatici: an, secili: ingilizce), NSSize(width: 980, height: 660), koyu: true, "kucuk.png")
    ciz(AnaGorunum(depo: depo, animsatici: an, secili: AnaGorunum.ozetID), NSSize(width: 1512, height: 944), koyu: true, "ozet.png")
    ciz(AnaGorunum(depo: depo, animsatici: an, secili: AnaGorunum.ozetID), NSSize(width: 980, height: 660), koyu: true, "ozet-kucuk.png")
    ciz(AliskanlikFormu(depo: depo, eski: nil) { _ in }, NSSize(width: 520, height: 740), koyu: true, "form.png")
    ciz(AliskanlikFormu(depo: depo, eski: depo.liste[0]) { _ in }, NSSize(width: 520, height: 740), koyu: true, "form-iki.png")
    let bosDepo = Depo(klasor: gecici.appendingPathComponent("bos", isDirectory: true))
    ciz(AnaGorunum(depo: bosDepo, animsatici: Animsatici(depo: bosDepo)), NSSize(width: 1280, height: 800), koyu: true, "bos.png")
}
