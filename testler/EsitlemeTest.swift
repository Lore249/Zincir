import Foundation

// Telefon, iCloud ve uyuyup uyanan bir Mac'i dakika dakika canlandırır.
// En kötü durum varsayılır: Mac bir maddeyi silerse, henüz inmemiş telefon işareti kaybolur.

var hata = 0
func ok(_ b: Bool, _ s: @autoclosure () -> String) { if !b { hata += 1; if hata < 15 { print("HATA", s()) } } }

struct Uretec: RandomNumberGenerator {
    var x: UInt64
    mutating func next() -> UInt64 { x ^= x << 13; x ^= x >> 7; x ^= x << 17; return x }
}
struct Oge { var uid: Int; var etiket: String; var vakit: Date; var tamam = false; var tamamGun: Gun? }
enum Is { case koy(Oge), tamamla(Int, Gun, uykuda: Bool), sil(Int) }

struct Sonuc { var tamamlanan = 0, silinen = 0, kacinilmaz = 0, kayip = 0 }

let tz = TimeZone(identifier: "Europe/Istanbul")!

func canlandir(_ tohum: UInt64, eskiSurum: Bool = false) -> Sonuc {
    var r = Uretec(x: tohum &* 2654435761 &+ 88172645463325252), s = Sonuc()
    let P = Takvim.gun(yil: 2027, ay: 1, gun: 4), gunSayisi = 40
    let t0 = Takvim.tarih(P, dakika: 0, tz)
    var a = Aliskanlik(ad: "Kitap", hedef: Int.random(in: 1...7, using: &r), dakika: Int.random(in: 1...287, using: &r) * 5, renk: 0, bugun: P)
    if Bool.random(using: &r) { a.dakika2 = Int.random(in: 1...287, using: &r) * 5; if a.dakika2 == a.dakika { a.dakika2 = nil } }
    if Int.random(in: 0..<3, using: &r) == 0 { a.tehlikede = true }
    var mac: [Int: Oge] = [:], tel: [Int: Oge] = [:], uid = 0
    var maceGiden: [(Int, Is)] = [], teleGiden: [(Int, Is)] = []
    var hafiza = EsitlemeHafizasi(), beklenen: Set<Gun> = [], silinenGun: Set<Gun> = []
    var uyanik = true, uyanma = 0, degisim = 60, sonGun = P, uyari: [Gun: Set<String>] = [:]
    var neden: [String] = [], aynianda: Set<Gun> = []

    func uygula(_ i: Is, _ d: inout [Int: Oge]) {
        switch i {
        case .koy(let o): if d[o.uid] == nil { d[o.uid] = o }
        case .tamamla(let u, let g, _): d[u]?.tamam = true; d[u]?.tamamGun = g
        case .sil(let u): d[u] = nil
        }
    }
    func esitle(_ dk: Int) {
        let simdi = t0.addingTimeInterval(Double(dk) * 60), bugun = Takvim.gun(simdi, tz)
        let sira = mac.keys.sorted()
        let maddeler = sira.enumerated().map { i, u -> Madde in
            let o = mac[u]!, e = Etiket.oku(o.etiket)!
            return Madde(no: i, id: e.id, gun: e.gun, etiket: o.etiket, tamam: o.tamam, tamamGun: o.tamamGun)
        }
        for i in telefonIsaretleri(maddeler, bugun: bugun) where i.id == a.id { a.yapilan.insert(i.gun) }
        let k = karariVer([a], bugun: bugun, simdi: simdi, maddeler: maddeler, hafiza: hafiza, duzenlenen: [],
                          temizlik: eskiSurum || dk - uyanma >= 5, tz)
        for n in k.sil { mac[sira[n]] = nil; teleGiden.append((dk + Int.random(in: 0...3, using: &r), .sil(sira[n]))) }
        for y in k.ekle {
            uid += 1
            let o = Oge(uid: uid, etiket: y.plan.etiket, vakit: y.vakit)
            mac[uid] = o
            teleGiden.append((dk + Int.random(in: 0...3, using: &r), .koy(o)))
            ok(!silinenGun.contains(y.plan.gun), "silinen geri geldi, tohum \(tohum)")
            ok(y.plan.gun == bugun, "bugün dışında bir güne yazıldı")
            ok(a.tehlikede != true || y.plan.kritik, "tehlikede modunda gereksiz anımsatıcı")
            ok(uyari[bugun, default: []].insert(y.plan.etiket).inserted, "aynı anımsatıcı iki kez, tohum \(tohum)")
        }
        hafiza = k.hafiza
        if dk - uyanma >= 5 {
            ok(mac.values.allSatisfy { Etiket.oku($0.etiket)!.gun == bugun && !$0.tamam }, "listede fazlalık, tohum \(tohum)")
            ok(mac.count <= (a.dakika2 == nil ? 1 : 2), "bir günde fazla madde")
        }
    }

    for dk in 0..<(gunSayisi * 1440) {
        let bugun = P + dk / 1440, bitis = dk > (gunSayisi - 1) * 1440
        if bitis && !uyanik { uyanik = true; uyanma = dk; esitle(dk) }
        if dk == degisim && !bitis {
            uyanik.toggle()
            degisim = dk + Int.random(in: 3...(uyanik ? 300 : 900), using: &r)
            if uyanik {
                uyanma = dk
                // Uykuda biriken işaretler uyandıktan 0-4 dakika sonra iner.
                maceGiden = maceGiden.map { (max($0.0, dk) + Int.random(in: 0...4, using: &r), $0.1) }
                sonGun = bugun
                esitle(dk)
            }
        }
        // iCloud teslimatı, sırayı koruyarak
        for (t, i) in teleGiden where t <= dk { uygula(i, &tel); _ = t }
        teleGiden.removeAll { $0.0 <= dk }
        if uyanik {
            let gelen = maceGiden.filter { $0.0 <= dk }
            maceGiden.removeAll { $0.0 <= dk }
            for (_, i) in gelen {
                // Telefonda dokunulduğu dakikada Mac de siliyorsa iCloud silmeyi seçebilir; önlenemez, ayrı sayılır.
                if case .tamamla(let u, let g, let uykuda) = i, mac[u] == nil {
                    if uykuda { neden.append("uykuda, gün \(g - P)") } else { s.kacinilmaz += 1; aynianda.insert(g) }
                }
                uygula(i, &mac)
            }
            if !gelen.isEmpty || dk % 60 == 0 || dk - uyanma == 5 || bugun != sonGun {
                if bugun != sonGun { uyanma = dk; sonGun = bugun }
                esitle(dk)
            }
            if Int.random(in: 0..<6000, using: &r) == 0 && !bitis { a.yapilan.insert(bugun); beklenen.insert(bugun); esitle(dk) }
        }
        // Kullanıcı telefonda
        if !bitis, let o = tel.values.filter({ !$0.tamam }).sorted(by: { $0.uid < $1.uid }).first, Int.random(in: 0..<700, using: &r) == 0 {
            let g = Etiket.oku(o.etiket)!.gun, gecikme = Int.random(in: 0...1, using: &r)
            if mac[o.uid] == nil { s.kacinilmaz += 1; continue }    // Mac'te silinmiş, haberi telefona varmamış
            if Int.random(in: 0..<5, using: &r) == 0 {
                tel[o.uid] = nil; s.silinen += 1
                if g == bugun { silinenGun.insert(g) }
                maceGiden.append((dk + gecikme, .sil(o.uid)))
                // Silme Mac'e inene kadar yeni madde yazılmış olabilir mi? esitle() denetler.
            } else {
                tel[o.uid]!.tamam = true; s.tamamlanan += 1
                beklenen.insert(min(g, bugun))
                maceGiden.append((dk + gecikme, .tamamla(o.uid, bugun, uykuda: !uyanik)))
            }
        }
    }
    let kayip = beklenen.subtracting(a.yapilan).filter { !aynianda.contains($0) && !aynianda.contains($0 + 1) }
    s.kayip = kayip.count
    if !eskiSurum {
        ok(kayip.isEmpty, "kaybolan işaret \(kayip.map { $0 - P }) \(neden), tohum \(tohum)")
        ok(a.yapilan.subtracting(beklenen).isEmpty, "yapılmamış gün işaretlendi, tohum \(tohum)")
    }
    return s
}

@main struct T { static func main() {
    let P = Takvim.gun(yil: 2027, ay: 1, gun: 4)
    func an(_ g: Gun, _ dk: Int) -> Date { Takvim.tarih(g, dakika: dk, tz) }
    func karar(_ a: Aliskanlik, _ g: Gun, _ dk: Int, _ m: [Madde] = [], _ h: EsitlemeHafizasi = .init(), duz: Set<String> = [], temiz: Bool = true) -> Karar {
        karariVer([a], bugun: g, simdi: an(g, dk), maddeler: m, hafiza: h, duzenlenen: duz, temizlik: temiz, tz)
    }
    var a = Aliskanlik(ad: "Spor", hedef: 7, dakika: 1260, renk: 0, bugun: P)
    a.dakika2 = 720
    let k1 = karar(a, P, 600)
    ok(k1.ekle.count == 2, "iki saat iki madde")
    // Biri silinince o gün ikisi de susar, düzenleyince geri gelir.
    let kalan = [Madde(no: 0, id: a.id, gun: P, etiket: Etiket.yaz(a.id, P, ikinci: true))]
    let k2 = karar(a, P, 610, kalan, k1.hafiza, temiz: false)
    ok(k2.ekle.isEmpty && k2.sil.isEmpty && k2.bekleyen, "silince yenisi yazılmaz, diğeri için iCloud beklenir")
    ok(karar(a, P, 616, kalan, k2.hafiza).sil == [0], "sonra diğeri de kalkar")
    ok(karar(a, P, 620, [], k2.hafiza).ekle.isEmpty, "susma hatırlanır")
    ok(karar(a, P, 630, [], k2.hafiza, duz: [a.id]).ekle.count == 2, "düzenleyince geri gelir")
    ok(karar(a, P + 1, 600, [], k2.hafiza).ekle.count == 2, "ertesi gün yine gelir")
    // Eski sürümden kalan üç günlük maddeler: yarınki bugün işaretlenirse bugüne sayılır.
    let yarin = Madde(no: 0, id: a.id, gun: P + 1, etiket: Etiket.yaz(a.id, P + 1), tamam: true, tamamGun: P)
    ok(telefonIsaretleri([yarin], bugun: P).first! == (a.id, P), "yarınki bugüne sayılır")
    let eski = (0..<3).map { Madde(no: $0, id: a.id, gun: P + $0, etiket: Etiket.yaz(a.id, P + $0)) }
    ok(karar(a, P, 600, eski).sil == [1, 2], "eski fazlalar temizlenir")
    ok(karar(a, P, 600, eski, temiz: false).sil.isEmpty && karar(a, P, 600, eski, temiz: false).bekleyen, "önce iCloud beklenir")
    // Saatinde uyuyan Mac: yalnızca zincir tehlikedeyse geç haber verir; saati geçmişe alan düzenleme bildirim atmaz.
    var u = a; u.dakika2 = nil; u.dakika = 720; var h = EsitlemeHafizasi(); h.sonEsitleme = an(P, 700)
    ok(karar(u, P, 800, [], h).ekle.isEmpty, "sıradan gün geç bildirim yok")
    u.yapilan = [P - 1]; u.baslangic = P - 1; u.kurallar[0].pazartesi = P - 7; h.sonEsitleme = an(P, 0)
    ok(karar(u, P, 800, [], h).ekle.first?.vakit == an(P, 802), "tehlikede geç bildirim")
    h.sonEsitleme = an(P, 790); ok(karar(u, P, 800, [], h).ekle.isEmpty, "uyanıkken geçen saat için yok")
    ok(try! JSONDecoder().decode(EsitlemeHafizasi.self, from: JSONEncoder().encode(k1.hafiza)) == k1.hafiza, "hafıza kaydı")

    var t = Sonuc(), e = Sonuc()
    for i in 1...1500 { let s = canlandir(UInt64(i)); t.tamamlanan += s.tamamlanan; t.silinen += s.silinen; t.kacinilmaz += s.kacinilmaz; t.kayip += s.kayip }
    print("canlandırma: \(t.tamamlanan) işaret, \(t.silinen) silme, kaybolan \(t.kayip), aynı anda silinen \(t.kacinilmaz); hata sayısı = \(hata)")
    let onceki = hata
    for i in 1...300 { e.kayip += canlandir(UInt64(i), eskiSurum: true).kayip }
    hata = onceki
    print("beklemeden silseydi 300 denemede kaybolan işaret: \(e.kayip)")
    if hata > 0 { exit(1) }
} }
