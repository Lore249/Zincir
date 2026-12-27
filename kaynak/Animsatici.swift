import Foundation
import EventKit
import AppKit

/// Apple Anımsatıcılar ile iki yönlü eşitleme.
/// Anımsatıcılar önceden, saatiyle birlikte yazılır; iCloud telefona taşır ve telefon
/// kendi başına uyarır. Bu yüzden Mac uykudayken de bildirim gelir, arka planda sayaç gerekmez.
final class Animsatici: ObservableObject {
    enum Hal: Equatable { case bekliyor, izinYok, yalnizMac, hazir, hata(String) }
    @Published private(set) var hal: Hal = .bekliyor

    /// Kaç günlük anımsatıcı önceden yazılsın (bugün dahil).
    private let ufuk = 3
    private let listeAdi = "Zincir"
    private let denemeID = "deneme"

    private let depo: Depo
    private let kasa = EKEventStore()
    private var izinli = false
    private var suruyor = false
    private var tekrar = false
    private var zamanlanan: DispatchWorkItem?
    /// Bu oturumda yazılan son hâl. Aynı plan ikinci kez yazılmaz: telefonda yapılan erteleme
    /// ezilmez ve kendi kaydımızın tetiklediği bildirim yeni bir kayda yol açmaz.
    private var yazilan: [String: Plan] = [:]
    private var esitlemeSayisi = 0
    private var kayitSayisi = 0

    init(depo: Depo) {
        self.depo = depo
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: kasa, queue: .main) { [weak self] _ in
            self?.yakindaEsitle(1)
        }
    }

    func basla() {
        let bitti: (Bool, Error?) -> Void = { [weak self] tamam, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.izinli = tamam
                if tamam { self.esitle() } else { self.hal = .izinYok }
            }
        }
        if #available(macOS 14.0, *) {
            kasa.requestFullAccessToReminders(completion: bitti)
        } else {
            kasa.requestAccess(to: .reminder, completion: bitti)
        }
    }

    /// Art arda gelen değişiklikleri tek eşitlemede toplar.
    func yakindaEsitle(_ saniye: Double) {
        zamanlanan?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.esitle() }
        zamanlanan = w
        DispatchQueue.main.asyncAfter(deadline: .now() + saniye, execute: w)
    }

    func esitle() {
        guard izinli else { return }
        if suruyor { tekrar = true; return }
        suruyor = true
        do {
            let hedef = try listeyiBul()
            let benimkiler = kasa.calendars(for: .reminder).filter { $0.title == listeAdi }
            let p = kasa.predicateForReminders(in: benimkiler)
            kasa.fetchReminders(matching: p) { [weak self] r in
                DispatchQueue.main.async { self?.isle(r ?? [], hedef) }
            }
        } catch {
            bitir(.hata(error.localizedDescription))
        }
    }

    private func bitir(_ h: Hal) {
        if hal != h { hal = h }
        suruyor = false
        esitlemeSayisi += 1
        UserDefaults.standard.set("\(h), eşitleme \(esitlemeSayisi), kayıt \(kayitSayisi)", forKey: "tani")
        if tekrar { tekrar = false; yakindaEsitle(0.5) }
    }

    private func listeyiBul() throws -> EKCalendar {
        let bulut = kasa.sources.first {
            $0.sourceType == .calDAV && $0.title.lowercased().contains("icloud")
                && !$0.calendars(for: .reminder).isEmpty
        }
        let adaylar = kasa.calendars(for: .reminder).filter { $0.title == listeAdi && $0.allowsContentModifications }
        if let bulut {
            if let c = adaylar.first(where: { $0.source.sourceIdentifier == bulut.sourceIdentifier }) { return c }
        } else if let c = adaylar.first {
            return c
        }
        guard let kaynak = bulut ?? kasa.defaultCalendarForNewReminders()?.source
                ?? kasa.sources.first(where: { $0.sourceType == .local }) else {
            throw NSError(domain: "Zincir", code: 1, userInfo: [NSLocalizedDescriptionKey: "Anımsatıcılar hesabı bulunamadı"])
        }
        let c = EKCalendar(for: .reminder, eventStore: kasa)
        c.title = listeAdi
        c.source = kaynak
        c.cgColor = NSColor.systemOrange.cgColor
        try kasa.saveCalendar(c, commit: true)
        return c
    }

    private func isle(_ hepsi: [EKReminder], _ liste: EKCalendar) {
        depo.gunuYenile()
        let bugun = depo.bugun, simdi = Date()

        // 1) Telefonda (veya Mac'te) tamamlananları zincire işle.
        for r in hepsi where r.isCompleted {
            if let e = Etiket.oku(r.notes), e.id != denemeID { depo.isaretle(e.id, e.gun) }
        }

        // 2) Olması gerekenle olanı karşılaştır; yalnızca farkı yaz.
        var istenen: [String: Plan] = [:]
        for a in depo.liste {
            for p in planla(a, bugun: bugun, ufuk: ufuk) { istenen[p.etiket] = p }
        }
        var degisen = false
        var yeniYazilan: [String: Plan] = [:]
        do {
            for r in hepsi {
                guard let e = Etiket.oku(r.notes) else { continue }   // kullanıcının kendi maddesi, dokunma
                if e.id == denemeID {
                    if r.isCompleted || e.gun < bugun { try kasa.remove(r, commit: false); degisen = true }
                    continue
                }
                if !r.isCompleted, r.calendar.calendarIdentifier == liste.calendarIdentifier,
                   let p = istenen.removeValue(forKey: e.etiket) {
                    if yazilan[p.etiket] != p, yaz(p, r, yeni: false, simdi) {
                        try kasa.save(r, commit: false)
                        degisen = true
                    }
                    yeniYazilan[p.etiket] = p
                } else {
                    try kasa.remove(r, commit: false)
                    degisen = true
                }
            }
            for p in istenen.values where Takvim.tarih(p.gun, dakika: p.dakika) > simdi {
                let r = EKReminder(eventStore: kasa)
                r.calendar = liste
                _ = yaz(p, r, yeni: true, simdi)
                try kasa.save(r, commit: false)
                yeniYazilan[p.etiket] = p
                degisen = true
            }
            if degisen { try kasa.commit(); kayitSayisi += 1 }
            yazilan = yeniYazilan
            bitir(liste.source.sourceType == .calDAV ? .hazir : .yalnizMac)
        } catch {
            kasa.reset()
            bitir(.hata(error.localizedDescription))
        }
    }

    /// Farklı alanları yazar; bir şey değiştiyse true döner.
    private func yaz(_ p: Plan, _ r: EKReminder, yeni: Bool, _ simdi: Date) -> Bool {
        var d = false
        if r.title != p.baslik { r.title = p.baslik; d = true }
        if r.notes != p.not { r.notes = p.not; d = true }
        let oncelik = p.kritik ? 1 : 0
        if r.priority != oncelik { r.priority = oncelik; d = true }

        // Saati geçmiş anımsatıcının vaktine dokunma: telefonda ertelenmiş olabilir.
        let vakit = Takvim.tarih(p.gun, dakika: p.dakika)
        let eski = r.dueDateComponents.flatMap { Calendar.current.date(from: $0) }
        if yeni || (vakit > simdi && eski != vakit) {
            r.dueDateComponents = Takvim.bilesen(p.gun, dakika: p.dakika)
            r.alarms?.forEach { r.removeAlarm($0) }
            r.addAlarm(EKAlarm(absoluteDate: vakit))
            d = true
        }
        return d
    }

    /// Telefona ulaşıp ulaşmadığını görmek için üç dakika sonraya tek bir anımsatıcı.
    /// Süre, iCloud'un anımsatıcıyı telefona vaktinden önce taşımasına yetsin diye üç dakika.
    func denemeGonder() {
        guard izinli else { return }
        do {
            let r = EKReminder(eventStore: kasa)
            r.calendar = try listeyiBul()
            r.title = "Zincir denemesi: bunu telefonunda görüyorsan bağlantı çalışıyor"
            r.notes = Etiket.yaz(denemeID, depo.bugun)
            let t = Date(timeIntervalSince1970: ((Date().timeIntervalSince1970 + 180) / 60).rounded(.up) * 60)
            r.dueDateComponents = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: t)
            r.addAlarm(EKAlarm(absoluteDate: t))
            try kasa.save(r, commit: true)
        } catch {
            hal = .hata(error.localizedDescription)
        }
    }
}
