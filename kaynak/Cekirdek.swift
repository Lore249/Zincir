import Foundation

// Gün = 1970-01-01'den beri geçen yerel gün sayısı. Tamsayı olduğu için
// karşılaştırma ve hafta hesabı takvim nesnesi gerektirmez.
typealias Gun = Int

enum Takvim {
    static func gun(_ t: Date, _ tz: TimeZone = .current) -> Gun {
        Int(((t.timeIntervalSince1970 + Double(tz.secondsFromGMT(for: t))) / 86400).rounded(.down))
    }
    /// Pazartesi = 0 … Pazar = 6
    static func haftaIci(_ g: Gun) -> Int { ((g + 3) % 7 + 7) % 7 }
    static func pazartesi(_ g: Gun) -> Gun { g - haftaIci(g) }

    private static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    static func ymd(_ g: Gun) -> DateComponents {
        utc.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: Double(g) * 86400))
    }
    static func gun(yil: Int, ay: Int, gun: Int) -> Gun {
        let d = utc.date(from: DateComponents(year: yil, month: ay, day: gun)) ?? Date(timeIntervalSince1970: 0)
        return Int((d.timeIntervalSince1970 / 86400).rounded())
    }
    static func yil(_ g: Gun) -> Int { ymd(g).year ?? 1970 }
    static func bilesen(_ g: Gun, dakika: Int) -> DateComponents {
        var c = ymd(g)
        c.hour = dakika / 60
        c.minute = dakika % 60
        return c
    }
    static func tarih(_ g: Gun, dakika: Int, _ tz: TimeZone = .current) -> Date {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = tz
        return c.date(from: bilesen(g, dakika: dakika)) ?? .distantPast
    }
}

/// Haftalık hedefin geçerli olduğu ilk pazartesi. Hedef değişince geçmiş haftalar etkilenmez.
struct Kural: Codable, Equatable {
    var pazartesi: Gun
    var hedef: Int
}

struct Aliskanlik: Codable, Identifiable, Equatable {
    var id: String
    var ad: String
    var dakika: Int          // anımsatma saati, gece yarısından itibaren dakika
    var dakika2: Int?        // isteğe bağlı ikinci saat; eski kayıtlarda yoktur
    var tehlikede: Bool?     // true: yalnızca zincir tehlikedeyken anımsat
    var renk: Int
    var baslangic: Gun
    var kurallar: [Kural]
    var yapilan: Set<Gun>

    init(ad: String, hedef: Int, dakika: Int, renk: Int, bugun: Gun) {
        id = String(UUID().uuidString.prefix(8)).lowercased()
        self.ad = ad
        self.dakika = dakika
        self.renk = renk
        baslangic = bugun
        kurallar = [Kural(pazartesi: Takvim.pazartesi(bugun), hedef: hedef)]
        yapilan = []
    }

    func hedef(_ g: Gun) -> Int {
        let p = Takvim.pazartesi(g)
        return (kurallar.last { $0.pazartesi <= p } ?? kurallar[0]).hedef
    }
    /// Düzenleme ekranında gösterilen, en son seçilen hedef.
    var sonHedef: Int { kurallar.last!.hedef }

    /// Hedefi düşürmek bu hafta geçerli olur; artırmak gelecek pazartesi başlar ki
    /// hafta ortasında zinciri kırmasın. Bugün eklenen alışkanlıkta hemen geçerlidir.
    mutating func hedefiDegistir(_ yeni: Int, bugun: Gun) {
        let bu = Takvim.pazartesi(bugun), simdiki = hedef(bugun)
        let from = (yeni <= simdiki || baslangic == bugun) ? bu : bu + 7
        kurallar.removeAll { $0.pazartesi >= from }
        if kurallar.last?.hedef != yeni { kurallar.append(Kural(pazartesi: from, hedef: yeni)) }
    }

    /// Son 7 gün (bugün dahil) işaretlenebilir; daha eskisi kilitlidir.
    func degisebilir(_ g: Gun, bugun: Gun) -> Bool {
        g <= bugun && g > bugun - 7 && g >= baslangic
    }
}

enum Durum: UInt8 { case yapildi, bos, kirildi, bekliyor }

struct Ozet: Equatable {
    var zincir = 0
    var enIyi = 0
    var kacan = 0            // zincir sürerken bu hafta boş geçen gün (bugün hariç)
    var haftaYapilan = 0
    var hedef = 1
    var durumlar: [Durum] = []   // baslangic … bugun

    var bosHak: Int { max(0, 7 - hedef - kacan) }
    var haftaTamam: Bool { haftaYapilan >= hedef }
    /// Bugün işaretlenmezse zincir kırılır.
    var kritik: Bool { durumlar.last == .bekliyor && zincir > 0 && kacan >= 7 - hedef }
}

/// Zincirin tek geçişte ilerleyen durumu.
/// Kural: haftada (7 - hedef) gün boş geçebilir, bir fazlası zinciri kırar.
struct Yuruyus {
    var zincir = 0, kacan = 0

    mutating func yeniGun(_ g: Gun) { if Takvim.haftaIci(g) == 0 { kacan = 0 } }
    mutating func yap() { zincir += 1 }
    /// true: zincir bu gün kırıldı
    mutating func kacir(hedef: Int) -> Bool {
        guard zincir > 0 else { return false }
        kacan += 1
        guard kacan > 7 - hedef else { return false }
        zincir = 0
        kacan = 0
        return true
    }
}

func ozetle(_ a: Aliskanlik, bugun: Gun) -> Ozet {
    var o = Ozet(), y = Yuruyus()
    o.hedef = a.hedef(bugun)
    guard bugun >= a.baslangic else { return o }
    o.durumlar.reserveCapacity(bugun - a.baslangic + 1)
    var hedef = a.hedef(a.baslangic)
    for g in a.baslangic...bugun {
        if Takvim.haftaIci(g) == 0 { hedef = a.hedef(g) }
        y.yeniGun(g)
        if a.yapilan.contains(g) {
            y.yap()
            o.enIyi = max(o.enIyi, y.zincir)
            o.durumlar.append(.yapildi)
        } else if g == bugun {
            o.durumlar.append(.bekliyor)
        } else {
            o.durumlar.append(y.kacir(hedef: hedef) ? .kirildi : .bos)
        }
    }
    o.zincir = y.zincir
    o.kacan = y.kacan
    let p = Takvim.pazartesi(bugun)
    o.haftaYapilan = (p...bugun).reduce(0) { $0 + (a.yapilan.contains($1) ? 1 : 0) }
    return o
}

// MARK: - Halkalar

enum HalkaHali: Equatable { case tam, yarim, bekliyor, bos, kirik, gelecek, yok }

func gunHali(_ a: Aliskanlik, _ o: Ozet, _ g: Gun, bugun: Gun) -> HalkaHali {
    if g > bugun { return .gelecek }
    let k = g - a.baslangic
    guard k >= 0, k < o.durumlar.count else { return .yok }
    switch o.durumlar[k] {
    case .yapildi: return .tam
    case .bos: return .bos
    case .kirildi: return .kirik
    case .bekliyor: return .bekliyor
    }
}

/// İlk halkadan başlayan 52 haftalık zincir. Dolunca sıradaki 52 haftaya geçer.
struct YilZinciri: Equatable {
    var ilkPazartesi: Gun
    var haller: [HalkaHali]
    var dolan = 0        // başlangıçtan beri hedefi tutan hafta
}

func yilZinciri(_ a: Aliskanlik, _ o: Ozet, bugun: Gun) -> YilZinciri {
    let bas = Takvim.pazartesi(a.baslangic), bu = Takvim.pazartesi(bugun)
    let blok = max(0, (bu - bas) / 7) / 52
    let ilk = bas + blok * 52 * 7
    var y = YilZinciri(ilkPazartesi: ilk, haller: [])
    y.haller.reserveCapacity(52)
    var p = bas
    while p < ilk + 52 * 7 {
        var h = HalkaHali.gelecek
        if p <= bu {
            var yapilan = 0, kirik = false
            for g in p..<(p + 7) {
                let d = gunHali(a, o, g, bugun: bugun)
                if d == .tam { yapilan += 1 }
                if d == .kirik { kirik = true }
            }
            if yapilan >= a.hedef(p) { h = .tam; y.dolan += 1 }
            else if p == bu { h = .bekliyor }
            else if kirik { h = .kirik }
            else { h = yapilan > 0 ? .yarim : .bos }
        }
        if p >= ilk { y.haller.append(h) }
        p += 7
    }
    return y
}

// MARK: - Yıllık özet

/// Bir takvim yılının gün gün dökümü. Zincirden bağımsızdır: kırılan zincirin günleri de sayılır.
struct YilOzeti: Equatable {
    var ilkGun: Gun                 // 1 Ocak
    var sayilar: [Int]              // her gün takılan halka sayısı
    var aylar: [Gun]                // her ayın ilk günü
    var aktifGun = 0
    var toplam = 0
    var enCok = 0                   // bir günde takılan en çok halka
    var enDoluAy: Int?              // 0 = Ocak
}

func yilOzeti(_ liste: [Aliskanlik], yil: Int) -> YilOzeti {
    let bas = Takvim.gun(yil: yil, ay: 1, gun: 1), son = Takvim.gun(yil: yil + 1, ay: 1, gun: 1)
    var y = YilOzeti(ilkGun: bas, sayilar: Array(repeating: 0, count: son - bas),
                     aylar: (1...12).map { Takvim.gun(yil: yil, ay: $0, gun: 1) })
    for a in liste {
        for g in a.yapilan where g >= bas && g < son { y.sayilar[g - bas] += 1 }
    }
    for n in y.sayilar where n > 0 {
        y.aktifGun += 1
        y.toplam += n
        y.enCok = max(y.enCok, n)
    }
    var enIyi = 0
    for ay in 0..<12 {
        let ilk = y.aylar[ay] - bas, sinir = (ay == 11 ? son : y.aylar[ay + 1]) - bas
        let t = y.sayilar[ilk..<sinir].reduce(0, +)
        if t > enIyi { enIyi = t; y.enDoluAy = ay }
    }
    return y
}

// MARK: - Anımsatıcı planı

struct Plan: Equatable {
    var etiket: String
    var gun: Gun
    var dakika: Int
    var baslik: String
    var not: String
    var kritik: Bool
}

enum Etiket {
    /// İkinci saatin etiketi "/2" ile biter; böylece aynı günün iki anımsatıcısı karışmaz.
    static func yaz(_ id: String, _ g: Gun, ikinci: Bool = false) -> String {
        let c = Takvim.ymd(g)
        let e = String(format: "zincir/%@/%04d-%02d-%02d", id as NSString, c.year!, c.month!, c.day!)
        return ikinci ? e + "/2" : e
    }
    /// Notun son satırındaki "zincir/<id>/<yyyy-aa-gg>" etiketini çözer.
    static func oku(_ not: String?) -> (id: String, gun: Gun, etiket: String)? {
        guard let satir = not?.split(separator: "\n").last(where: { $0.hasPrefix("zincir/") }) else { return nil }
        let p = satir.split(separator: "/")
        guard p.count == 3 || (p.count == 4 && p[3] == "2") else { return nil }
        let t = p[2].split(separator: "-").compactMap { Int($0) }
        guard t.count == 3 else { return nil }
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        guard let d = c.date(from: DateComponents(year: t[0], month: t[1], day: t[2])) else { return nil }
        return (String(p[1]), Int((d.timeIntervalSince1970 / 86400).rounded()), String(satir))
    }
}

/// Bugün ve sonraki günler için, "o güne kadar hiç işaretlenmezse" varsayımıyla
/// anımsatıcı üretir. İşaretleme oldukça plan yeniden hesaplanır.
func planla(_ a: Aliskanlik, bugun: Gun, ufuk: Int) -> [Plan] {
    let o = ozetle(a, bugun: bugun)
    var y = Yuruyus(zincir: o.zincir, kacan: o.kacan)
    var hafta = o.haftaYapilan
    var sonuc: [Plan] = []
    for g in bugun..<(bugun + ufuk) {
        if g != bugun {
            y.yeniGun(g)
            if Takvim.haftaIci(g) == 0 { hafta = 0 }
        }
        if g == bugun && a.yapilan.contains(g) { continue }
        let hedef = a.hedef(g)
        if hafta < hedef && g >= a.baslangic {
            let kritik = y.zincir > 0 && y.kacan >= 7 - hedef
            let baslik: String, ek: String
            if kritik {
                baslik = "\(a.ad): bugün yapmazsan \(y.zincir) günlük zincir kırılır"
                ek = "Boş gün hakkın kalmadı"
            } else if y.zincir > 0 {
                baslik = "\(a.ad): bugün henüz işaretlemedin"
                ek = "Zincir \(y.zincir) gün · \(7 - hedef - y.kacan) boş gün hakkın var"
            } else if a.tehlikede == true {
                baslik = "\(a.ad): bugün başlamazsan bu haftanın hedefi kaçar"
                ek = "Hedefe yetişmek için son gün"
            } else {
                baslik = "\(a.ad): zinciri bugün başlat"
                ek = "İlk halka seni bekliyor"
            }
            // Zincir yokken "tehlike", bu haftanın hedefine yetişmek için son gündür;
            // yoksa kırılan ya da yeni başlayan bir alışkanlık hiç anımsatılmazdı.
            let sonSans = y.zincir == 0 && 7 - Takvim.haftaIci(g) == hedef - hafta
            let sessiz = a.tehlikede == true && !kritik && !sonSans
            for (dk, ikinci) in [(a.dakika, false), (a.dakika2, true)] {
                guard let dk, !sessiz else { continue }
                let e = Etiket.yaz(a.id, g, ikinci: ikinci)
                let sonraki = a.dakika2 != nil && dk == max(a.dakika, a.dakika2 ?? 0)
                sonuc.append(Plan(etiket: e, gun: g, dakika: dk,
                                  baslik: sonraki ? baslik.replacingOccurrences(of: "bugün henüz", with: "bugün hâlâ") : baslik,
                                  not: "Bu hafta \(hafta)/\(hedef) · \(ek)\nYaptıysan tamamlandı olarak işaretle, zincire işlenir.\n\(e)",
                                  kritik: kritik))
            }
        }
        _ = y.kacir(hedef: hedef)
    }
    return sonuc
}
