import Foundation
import Combine

/// Alışkanlıklar tek küçük bir JSON dosyasında durur; yalnızca değişince yazılır.
/// Bu dosyadaki her şey ana iş parçacığında çağrılır.
final class Depo: ObservableObject {
    @Published private(set) var liste: [Aliskanlik] = []
    @Published private(set) var bugun: Gun = Takvim.gun(Date())
    private(set) var ozetler: [String: Ozet] = [:]
    var degisti: () -> Void = {}

    private let dosya: URL
    private let yedek: URL

    init(klasor: URL? = nil) {
        let k = klasor ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Zincir", isDirectory: true)
        try? FileManager.default.createDirectory(at: k, withIntermediateDirectories: true)
        dosya = k.appendingPathComponent("zincir.json")
        yedek = k.appendingPathComponent("zincir.yedek.json")

        if let l = Self.oku(dosya) {
            liste = l
            try? FileManager.default.removeItem(at: yedek)
            try? FileManager.default.copyItem(at: dosya, to: yedek)
        } else {
            if FileManager.default.fileExists(atPath: dosya.path) {
                // Bozuk dosyanın üstüne yazma, kenara al.
                let ad = "zincir.bozuk-\(Int(Date().timeIntervalSince1970)).json"
                try? FileManager.default.moveItem(at: dosya, to: k.appendingPathComponent(ad))
            }
            liste = Self.oku(yedek) ?? []
        }
        for a in liste { ozetler[a.id] = ozetle(a, bugun: bugun) }
    }

    private static func oku(_ u: URL) -> [Aliskanlik]? {
        guard let d = try? Data(contentsOf: u),
              let l = try? JSONDecoder().decode([Aliskanlik].self, from: d) else { return nil }
        return l.filter { !$0.kurallar.isEmpty }
    }

    private func kaydet() {
        guard let d = try? JSONEncoder().encode(liste) else { return }
        do { try d.write(to: dosya, options: .atomic) } catch { NSLog("Zincir kaydedilemedi: \(error)") }
    }

    func ozet(_ a: Aliskanlik) -> Ozet { ozetler[a.id] ?? ozetle(a, bugun: bugun) }

    /// Bugün yapılması hâlâ beklenenler (haftalık hedefi dolanlar hariç).
    var kalan: Int {
        liste.reduce(0) { n, a in
            let o = ozet(a)
            return n + (o.durumlar.last == .bekliyor && !o.haftaTamam ? 1 : 0)
        }
    }

    /// Gün değiştiyse özetleri yeniler.
    @discardableResult
    func gunuYenile() -> Bool {
        let g = Takvim.gun(Date())
        guard g != bugun else { return false }
        for a in liste { ozetler[a.id] = ozetle(a, bugun: g) }
        bugun = g
        degisti()
        return true
    }

    private func guncelle(_ id: String, _ is_: (inout Aliskanlik) -> Void) {
        guard let i = liste.firstIndex(where: { $0.id == id }) else { return }
        var a = liste[i]
        is_(&a)
        guard a != liste[i] else { return }
        ozetler[id] = ozetle(a, bugun: bugun)
        liste[i] = a
        kaydet()
        degisti()
    }

    func degistir(_ id: String, _ g: Gun) {
        let b = bugun
        guncelle(id) { a in
            guard a.degisebilir(g, bugun: b) else { return }
            if a.yapilan.remove(g) == nil { a.yapilan.insert(g) }
        }
    }

    /// Telefonda tamamlanan anımsatıcıdan gelen işaret.
    func isaretle(_ id: String, _ g: Gun) {
        let b = bugun
        guncelle(id) { a in
            if g <= b && g >= a.baslangic { a.yapilan.insert(g) }
        }
    }

    /// Henüz kullanılmayan ilk renk.
    var siradakiRenk: Int {
        let kullanilan = Set(liste.map(\.renk))
        return (0..<Tema.hepsi.count).first { !kullanilan.contains($0) } ?? liste.count % Tema.hepsi.count
    }

    @discardableResult
    func ekle(ad: String, hedef: Int, dakika: Int, dakika2: Int?, tehlikede: Bool, renk: Int) -> String {
        var a = Aliskanlik(ad: ad, hedef: hedef, dakika: dakika, renk: renk, bugun: bugun)
        a.dakika2 = dakika2
        a.tehlikede = tehlikede ? true : nil
        ozetler[a.id] = ozetle(a, bugun: bugun)
        liste.append(a)
        kaydet()
        degisti()
        return a.id
    }

    func duzenle(_ id: String, ad: String, hedef: Int, dakika: Int, dakika2: Int?, tehlikede: Bool, renk: Int) {
        let b = bugun
        guncelle(id) { a in
            a.ad = ad
            a.dakika = dakika
            a.dakika2 = dakika2
            a.tehlikede = tehlikede ? true : nil
            a.renk = renk
            if a.sonHedef != hedef { a.hedefiDegistir(hedef, bugun: b) }
        }
    }

    func sil(_ id: String) {
        liste.removeAll { $0.id == id }
        ozetler[id] = nil
        kaydet()
        degisti()
    }
}
