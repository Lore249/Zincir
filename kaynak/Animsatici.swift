import Foundation
import EventKit
import AppKit
import Network

/// Apple Anımsatıcılar ile iki yönlü eşitleme.
/// Listede yalnızca bugünün anımsatıcıları durur; iCloud telefona taşır ve telefon vaktinde kendi uyarır.
/// Neyin yazılıp silineceğine Karar.swift karar verir, burası yalnızca uygular.
final class Animsatici: ObservableObject {
    enum Hal: Equatable { case bekliyor, izinYok, listeYok, yalnizMac, hazir, hata(String) }
    @Published private(set) var hal: Hal = .bekliyor

    private let listeAdi = "Zincir"
    private let denemeID = "deneme"
    /// Mac uyanınca iCloud'un telefondaki işaretleri indirmesine tanınan süre.
    private let sabir: TimeInterval = 5 * 60

    private let depo: Depo
    private let kasa = EKEventStore()
    private let ag = NWPathMonitor()
    private var agVar = true
    private var izinli = false
    private var suruyor = false
    private var tekrar = false
    private var zamanlanan: DispatchWorkItem?
    private var temizlikZamani = Date().addingTimeInterval(5 * 60)
    private var temizlikIsi: DispatchWorkItem?
    private var duzenlenen: Set<String> = []
    private var ustUsteHata = 0
    private var hafiza: EsitlemeHafizasi
    private var esitlemeSayisi = 0
    private var kayitSayisi = 0

    private var ayar: UserDefaults { .standard }
    private var listeKimligi: String? {
        get { ayar.string(forKey: "listeKimligi") }
        set { ayar.set(newValue, forKey: "listeKimligi") }
    }

    init(depo: Depo) {
        self.depo = depo
        hafiza = UserDefaults.standard.data(forKey: "esitleme")
            .flatMap { try? JSONDecoder().decode(EsitlemeHafizasi.self, from: $0) } ?? EsitlemeHafizasi()
    }

    func basla() {
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: kasa, queue: .main) { [weak self] _ in
            self?.yakindaEsitle(1)
        }
        ag.pathUpdateHandler = { [weak self] p in
            let v = p.status == .satisfied
            DispatchQueue.main.async {
                guard let self, self.agVar != v else { return }
                self.agVar = v
                if v { self.uyandi(2) }     // bağlantı geldi: önce telefondakiler insin
            }
        }
        ag.start(queue: DispatchQueue(label: "zincir.ag", qos: .utility))

        let bitti: (Bool, Error?) -> Void = { [weak self] tamam, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.izinli = tamam
                if tamam { self.simdiEsitle() } else { self.hal = .izinYok }
            }
        }
        if #available(macOS 14.0, *) {
            kasa.requestFullAccessToReminders(completion: bitti)
        } else {
            kasa.requestAccess(to: .reminder, completion: bitti)
        }
    }

    /// Mac uyandı, gün değişti ya da internet geldi.
    func uyandi(_ gecikme: Double) {
        temizlikZamani = Date().addingTimeInterval(sabir)
        if izinli { kasa.refreshSourcesIfNecessary() }
        yakindaEsitle(gecikme)
    }

    /// iCloud'dan yenisini isteyip hemen eşitler (pencere ya da menü açılınca, saatte bir).
    func simdiEsitle() {
        guard izinli else { return }
        kasa.refreshSourcesIfNecessary()
        esitle()
    }

    /// Kullanıcı alışkanlığı düzenledi: susturma kalkar, değişiklik beklemeden yazılır.
    func duzenlendi(_ id: String) {
        duzenlenen.insert(id)
        yakindaEsitle(0.5)
    }

    /// Art arda gelen değişiklikleri tek eşitlemede toplar.
    func yakindaEsitle(_ saniye: Double) {
        zamanlanan?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.esitle() }
        zamanlanan = w
        DispatchQueue.main.asyncAfter(deadline: .now() + saniye, execute: w)
    }

    private func esitle() {
        guard izinli else { return }
        if suruyor { tekrar = true; return }
        suruyor = true
        do {
            guard let hedef = try listeyiBul() else { return bitir(.listeYok) }
            let benimkiler = kasa.calendars(for: .reminder).filter {
                $0.title == listeAdi || $0.calendarIdentifier == hedef.calendarIdentifier
            }
            kasa.fetchReminders(matching: kasa.predicateForReminders(in: benimkiler)) { [weak self] r in
                DispatchQueue.main.async {
                    guard let self else { return }
                    // Okunamadıysa boş liste sanma: "hepsini kullanıcı sildi" sonucu çıkardı.
                    if let r { self.isle(r, hedef) } else { self.bitir(.hata("Anımsatıcılar okunamadı")) }
                }
            }
        } catch {
            bitir(.hata(error.localizedDescription))
        }
    }

    private func bitir(_ h: Hal) {
        if hal != h { hal = h }
        suruyor = false
        esitlemeSayisi += 1
        ayar.set("\(h), eşitleme \(esitlemeSayisi), kayıt \(kayitSayisi), listede \(hafiza.yazilan.count)", forKey: "tani")
        if case .hata = h {
            ustUsteHata += 1
            if ustUsteHata <= 5 { yakindaEsitle(30 * Double(ustUsteHata)) }
        } else {
            ustUsteHata = 0
        }
        if tekrar { tekrar = false; yakindaEsitle(0.5) }
    }

    /// nil: kullanıcı listeyi silmiş. Kendiliğinden geri getirilmez, ekranda sorulur.
    private func listeyiBul() throws -> EKCalendar? {
        let hepsi = kasa.calendars(for: .reminder).filter(\.allowsContentModifications)
        if let k = listeKimligi, let c = hepsi.first(where: { $0.calendarIdentifier == k }) { return c }

        let bulut = kasa.sources.first {
            $0.sourceType == .calDAV && $0.title.lowercased().contains("icloud")
                && !$0.calendars(for: .reminder).isEmpty
        }
        let adaylar = hepsi.filter { $0.title == listeAdi }
        if let c = adaylar.first(where: { $0.source.sourceIdentifier == bulut?.sourceIdentifier })
            ?? (bulut == nil || listeKimligi != nil ? adaylar.first : nil) {
            listeyiBenimse(c)
            return c
        }
        if listeKimligi != nil { return nil }

        guard let kaynak = bulut ?? kasa.defaultCalendarForNewReminders()?.source
                ?? kasa.sources.first(where: { $0.sourceType == .local }) else {
            throw NSError(domain: "Zincir", code: 1, userInfo: [NSLocalizedDescriptionKey: "Anımsatıcılar hesabı bulunamadı"])
        }
        let c = EKCalendar(for: .reminder, eventStore: kasa)
        c.title = listeAdi
        c.source = kaynak
        c.cgColor = NSColor.systemOrange.cgColor
        try kasa.saveCalendar(c, commit: true)
        listeyiBenimse(c)
        return c
    }

    private func listeyiBenimse(_ c: EKCalendar) {
        // Liste değiştiyse eskisinde olup burada olmayanlar "silinmiş" sayılmamalı.
        if listeKimligi != nil { hafizayiYaz(EsitlemeHafizasi(susan: hafiza.susan)) }
        listeKimligi = c.calendarIdentifier
    }

    func listeyiYenidenKur() {
        listeKimligi = nil
        hafizayiYaz(EsitlemeHafizasi())
        simdiEsitle()
    }

    private func hafizayiYaz(_ h: EsitlemeHafizasi) {
        hafiza = h
        if let d = try? JSONEncoder().encode(h) { ayar.set(d, forKey: "esitleme") }
    }

    private func isle(_ hepsi: [EKReminder], _ liste: EKCalendar) {
        depo.gunuYenile()
        let simdi = Date()
        var maddeler: [Madde] = [], denemeler: [EKReminder] = []
        for (i, r) in hepsi.enumerated() {
            guard let e = Etiket.oku(r.notes) else { continue }     // kullanıcının kendi maddesi, dokunma
            if e.id == denemeID { denemeler.append(r); continue }
            maddeler.append(Madde(no: i, id: e.id, gun: e.gun, etiket: e.etiket, tamam: r.isCompleted,
                                  tamamGun: r.completionDate.map { Takvim.gun($0) },
                                  dogruListede: r.calendar.calendarIdentifier == liste.calendarIdentifier))
        }
        for i in telefonIsaretleri(maddeler, bugun: depo.bugun) { depo.isaretle(i.id, i.gun) }

        let islenen = duzenlenen
        let temizlik = agVar && simdi >= temizlikZamani
        let k = karariVer(depo.liste, bugun: depo.bugun, simdi: simdi, maddeler: maddeler,
                          hafiza: hafiza, duzenlenen: islenen, temizlik: temizlik)
        do {
            var degisen = false
            for n in k.sil { try kasa.remove(hepsi[n], commit: false); degisen = true }
            for g in k.guncelle where yaz(g.plan, hepsi[g.no], simdi) {
                try kasa.save(hepsi[g.no], commit: false)
                degisen = true
            }
            for y in k.ekle {
                let r = EKReminder(eventStore: kasa)
                r.calendar = liste
                _ = yaz(y.plan, r, simdi)
                vaktiYaz(y.vakit, r)
                try kasa.save(r, commit: false)
                degisen = true
            }
            for r in denemeler where r.isCompleted || (r.creationDate ?? .distantPast) < simdi.addingTimeInterval(-3600) {
                try kasa.remove(r, commit: false)
                degisen = true
            }
            if degisen { try kasa.commit(); kayitSayisi += 1 }
            hafizayiYaz(k.hafiza)
            duzenlenen.subtract(islenen)
            if k.bekleyen { temizligiKur() }
            bitir(liste.source.sourceType == .calDAV ? .hazir : .yalnizMac)
        } catch {
            kasa.reset()
            bitir(.hata(error.localizedDescription))
        }
    }

    /// Yalnızca bekleyen iş varken, tek seferlik.
    private func temizligiKur() {
        temizlikIsi?.cancel()
        guard agVar else { return }         // internet gelince uyandi() yeniden kurar
        let w = DispatchWorkItem { [weak self] in self?.esitle() }
        temizlikIsi = w
        DispatchQueue.main.asyncAfter(deadline: .now() + max(1, temizlikZamani.timeIntervalSinceNow + 1), execute: w)
    }

    private func vaktiYaz(_ t: Date, _ r: EKReminder) {
        r.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: t)
        r.alarms?.forEach { r.removeAlarm($0) }
        r.addAlarm(EKAlarm(absoluteDate: t))
    }

    /// Farklı alanları yazar; bir şey değiştiyse true döner.
    private func yaz(_ p: Plan, _ r: EKReminder, _ simdi: Date) -> Bool {
        var d = false
        if r.title != p.baslik { r.title = p.baslik; d = true }
        if r.notes != p.not { r.notes = p.not; d = true }
        let oncelik = p.kritik ? 1 : 0
        if r.priority != oncelik { r.priority = oncelik; d = true }
        // Saati geçmiş anımsatıcının vaktine dokunma: telefonda ertelenmiş olabilir.
        let vakit = Takvim.tarih(p.gun, dakika: p.dakika)
        if vakit > simdi, r.dueDateComponents.flatMap({ Calendar.current.date(from: $0) }) != vakit {
            vaktiYaz(vakit, r)
            d = true
        }
        return d
    }

    /// Telefona ulaşıp ulaşmadığını görmek için üç dakika sonraya tek bir anımsatıcı.
    /// Bir saat sonra listeden kendiliğinden kalkar.
    func denemeGonder() {
        guard izinli else { return }
        do {
            guard let liste = try listeyiBul() else { hal = .listeYok; return }
            let r = EKReminder(eventStore: kasa)
            r.calendar = liste
            r.title = "Zincir denemesi: bunu telefonunda görüyorsan bağlantı çalışıyor"
            r.notes = Etiket.yaz(denemeID, depo.bugun)
            vaktiYaz(Date(timeIntervalSince1970: ((Date().timeIntervalSince1970 + 180) / 60).rounded(.up) * 60), r)
            try kasa.save(r, commit: true)
        } catch {
            hal = .hata(error.localizedDescription)
        }
    }

    /// Kullanıcının bilmesi gereken bir sorun varsa açıklaması.
    var sorun: String? {
        switch hal {
        case .bekliyor, .hazir: return nil
        case .izinYok: return "Anımsatıcılar izni kapalı, telefonuna bir şey gitmez."
        case .listeYok: return "Zincir listesi silinmiş, anımsatıcılar durdu."
        case .yalnizMac: return "Liste yalnızca bu Mac'te. iCloud'da Anımsatıcılar'ı aç."
        case .hata(let m): return "Eşitlenemedi: \(m)"
        }
    }
}
