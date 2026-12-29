import Foundation

// Eşitleme kararları. EventKit bilmez, bu yüzden testlerde telefon, iCloud gecikmesi ve
// uyuyan Mac canlandırılarak denenebilir (testler/EsitlemeTest.swift).

/// Anımsatıcılar listesinde Zincir'e ait bir maddenin o anki hâli.
struct Madde {
    var no: Int              // çağıranın dizisindeki yeri
    var id: String
    var gun: Gun
    var etiket: String
    var tamam = false
    var tamamGun: Gun?       // tamamlandı olarak işaretlendiği gün
    var dogruListede = true
}

/// Uygulama kapansa da hatırlanması gerekenler.
struct EsitlemeHafizasi: Codable, Equatable {
    /// Listede olması gereken, bizim yazdığımız maddeler. Listede yoksa kullanıcı silmiştir.
    var yazilan: [String: Plan] = [:]
    /// Kullanıcının anımsatıcısını sildiği günler: o gün o alışkanlık için yenisi yazılmaz.
    var susan: [String: Gun] = [:]
    var sonEsitleme: Date?
}

struct Karar {
    var sil: [Int] = []
    var guncelle: [(no: Int, plan: Plan)] = []
    var ekle: [(plan: Plan, vakit: Date)] = []
    /// Bekletilen bir iş var: iCloud'a süre tanındıktan sonra yeniden bakılmalı.
    var bekleyen = false
    var hafiza = EsitlemeHafizasi()
}

/// Telefonda tamamlananların hangi güne yazılacağı.
/// Vaktinden önce işaretlenen, işaretlendiği güne sayılır; gece yarısından sonra işaretlenen dünkü madde düne.
func telefonIsaretleri(_ maddeler: [Madde], bugun: Gun) -> [(id: String, gun: Gun)] {
    maddeler.filter(\.tamam).map { ($0.id, min($0.gun, $0.tamamGun ?? $0.gun, bugun)) }
}

/// - temizlik: iCloud'a süre tanındı mı? Tanınmadıysa, telefonda az önce işaretlenmiş olabilecek
///   hiçbir maddeye dokunulmaz; yoksa henüz inmemiş işaret kaybolurdu.
/// - duzenlenen: kullanıcının az önce düzenlediği alışkanlıklar; onlarda beklemeye gerek yoktur.
func karariVer(_ liste: [Aliskanlik], bugun: Gun, simdi: Date, maddeler: [Madde],
               hafiza: EsitlemeHafizasi, duzenlenen: Set<String>, temizlik: Bool,
               _ tz: TimeZone = .current) -> Karar {
    var k = Karar()
    var h = hafiza
    let alis = Dictionary(liste.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    let duran = Set(maddeler.map(\.etiket))

    // 1) Yazmıştık, artık yok: kullanıcı silmiş. O gün için bir daha yazma.
    for (etiket, p) in hafiza.yazilan where !duran.contains(etiket) {
        h.yazilan[etiket] = nil
        if p.gun >= bugun, let e = Etiket.oku(etiket) { h.susan[e.id] = max(h.susan[e.id] ?? p.gun, p.gun) }
    }
    for id in duzenlenen { h.susan[id] = nil }
    h.susan = h.susan.filter { $0.value >= bugun && alis[$0.key] != nil }

    // 2) Listede yalnızca bugünün anımsatıcıları durur.
    var istenen: [String: Plan] = [:]
    for a in liste where h.susan[a.id] != bugun {
        for p in planla(a, bugun: bugun, ufuk: 1) { istenen[p.etiket] = p }
    }

    // 3) Duranları tek tek değerlendir.
    var gorulen: Set<String> = []
    for m in maddeler {
        if m.tamam {
            k.sil.append(m.no)
            h.yazilan[m.etiket] = nil
            continue
        }
        let serbest = temizlik || duzenlenen.contains(m.id)
        if m.dogruListede, !gorulen.contains(m.etiket), let p = istenen[m.etiket] {
            gorulen.insert(m.etiket)
            if h.yazilan[m.etiket] == p { continue }
            if serbest {
                k.guncelle.append((m.no, p))
                h.yazilan[m.etiket] = p
            } else {
                k.bekleyen = true
            }
            continue
        }
        let gereksiz = alis[m.id] == nil                              // alışkanlık silinmiş
            || alis[m.id]!.yapilan.contains(m.gun)                    // gün zaten işaretli
            || gorulen.contains(m.etiket)                             // aynısından bir tane daha
        if serbest || gereksiz {
            k.sil.append(m.no)
            if !gorulen.contains(m.etiket) { h.yazilan[m.etiket] = nil }
        } else {
            k.bekleyen = true
        }
    }

    // 4) Eksikleri yaz.
    for p in istenen.values.sorted(by: { ($0.dakika, $0.etiket) < ($1.dakika, $1.etiket) }) where !gorulen.contains(p.etiket) {
        let vakit = Takvim.tarih(p.gun, dakika: p.dakika, tz)
        if vakit > simdi {
            k.ekle.append((p, vakit))
            h.yazilan[p.etiket] = p
        } else if p.kritik, let son = hafiza.sonEsitleme, son < vakit {
            // Saat gelirken Mac uyuyordu ve zincir bugün kırılacak: geç de olsa haber ver.
            let gec = Date(timeIntervalSince1970: ((simdi.timeIntervalSince1970 + 120) / 60).rounded(.up) * 60)
            if Takvim.gun(gec, tz) == bugun {
                k.ekle.append((p, gec))
                h.yazilan[p.etiket] = p
            }
        }
    }
    h.sonEsitleme = simdi
    k.hafiza = h
    return k
}
