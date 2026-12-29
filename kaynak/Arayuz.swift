import SwiftUI
import ServiceManagement

func bicim(_ f: String) -> DateFormatter {
    let d = DateFormatter()
    d.locale = Locale(identifier: "tr_TR")
    d.dateFormat = f
    return d
}
let uzunTarih = bicim("d MMMM EEEE")
let kisaTarih = bicim("d MMM")
private let gunAdlari = ["Pazartesi", "Salı", "Çarşamba", "Perşembe", "Cuma", "Cumartesi", "Pazar"]

func metin(_ g: Gun, _ f: DateFormatter) -> String { f.string(from: Takvim.tarih(g, dakika: 720)) }
private func saatMetni(_ dk: Int) -> String { String(format: "%02d:%02d", dk / 60, dk % 60) }

func yazi(_ boy: CGFloat, _ kalin: Font.Weight = .regular) -> Font {
    .system(size: boy, weight: kalin, design: .rounded)
}

private func halAdi(_ h: HalkaHali) -> String {
    switch h {
    case .tam: return "yapıldı"
    case .yarim: return "eksik"
    case .bekliyor: return "bekliyor"
    case .bos: return "boş gün"
    case .kirik: return "zincir kırıldı"
    case .gelecek: return "henüz gelmedi"
    case .yok: return "başlamadan önce"
    }
}

// MARK: - Ana görünüm

struct FormVeri: Identifiable {
    let id = UUID()
    var aliskanlik: Aliskanlik?
}

struct AnaGorunum: View {
    @ObservedObject var depo: Depo
    let animsatici: Animsatici
    @State private var secili: String?
    @State private var form: FormVeri?
    @State private var silinecek: Aliskanlik?
    @Environment(\.accessibilityReduceMotion) private var azHareket

    init(depo: Depo, animsatici: Animsatici, secili: String? = nil) {
        _depo = ObservedObject(wrappedValue: depo)
        self.animsatici = animsatici
        _secili = State(initialValue: secili)
    }

    /// Sol sütunda alışkanlık yerine yıllık özet seçiliyken `secili` bu değeri taşır.
    static let ozetID = "yillik-ozet"
    private var ozetMi: Bool { secili == Self.ozetID && !depo.liste.isEmpty }

    private var secim: Aliskanlik? {
        ozetMi ? nil : depo.liste.first { $0.id == secili }
            ?? depo.liste.first { depo.ozet($0).durumlar.last == .bekliyor }
            ?? depo.liste.first
    }

    var body: some View {
        let a = secim
        let t = ozetMi ? Tema.gece : Tema.al(a?.renk ?? 5)
        HStack(spacing: 0) {
            YanSutun(depo: depo, animsatici: animsatici, tema: t, seciliID: ozetMi ? Self.ozetID : a?.id,
                     sec: { secili = $0 }, ekle: { form = FormVeri() })
                .frame(width: 320)
                .background(t.yan)
            Group {
                if let a {
                    Sahne(depo: depo, a: a, o: depo.ozet(a), bugun: depo.bugun, tema: t,
                          duzenle: { form = FormVeri(aliskanlik: a) }, sil: { silinecek = a },
                          ozetiAc: { secili = Self.ozetID })
                        .id(a.id)
                } else if ozetMi {
                    YillikOzet(depo: depo, tema: t) { secili = $0 }
                } else {
                    IlkHalka(tema: t) { form = FormVeri() }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(t.zemin)
        }
        .foregroundStyle(.white)
        .ignoresSafeArea()
        .animation(azHareket ? nil : .easeOut(duration: 0.25), value: ozetMi ? -1 : (a?.renk ?? 5))
        .environment(\.locale, Locale(identifier: "tr_TR"))
        .sheet(item: $form) { v in
            AliskanlikFormu(depo: depo, eski: v.aliskanlik) { secili = $0 }
        }
        .alert("\(silinecek?.ad ?? "") silinsin mi?", isPresented: Binding(
            get: { silinecek != nil }, set: { if !$0 { silinecek = nil } })) {
            Button("Sil", role: .destructive) {
                if let a = silinecek { depo.sil(a.id) }
                silinecek = nil
            }
            Button("Vazgeç", role: .cancel) { silinecek = nil }
        } message: {
            Text("Zinciri ve bütün geçmişi silinir. Geri alınamaz.")
        }
    }
}

// MARK: - Sol sütun: bugün

struct YanSutun: View {
    @ObservedObject var depo: Depo
    let animsatici: Animsatici
    let tema: Tema
    let seciliID: String?
    let sec: (String) -> Void
    let ekle: () -> Void

    private var selam: String {
        let s = Calendar.current.component(.hour, from: Date())
        let k = s < 5 ? "İyi geceler" : s < 12 ? "Günaydın" : s < 18 ? "İyi günler" : "İyi akşamlar"
        guard let ad = NSFullUserName().split(separator: " ").first else { return k }
        return "\(k), \(ad)"
    }
    private var durum: String {
        if depo.liste.isEmpty { return "Zincirin seni bekliyor" }
        let k = depo.kalan
        return k == 0 ? "Bugünün halkaları tamam" : "Bugün \(k) halka eksik"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 5) {
                Text(selam).font(yazi(26, .bold)).lineLimit(1).minimumScaleFactor(0.7)
                Text(metin(depo.bugun, uzunTarih)).font(yazi(15))
                Text(durum).font(yazi(15, .semibold)).foregroundStyle(tema.halka)
            }
            .padding(.horizontal, 24)
            .padding(.top, 56)
            .padding(.bottom, 24)

            ScrollView {
                LazyVStack(spacing: 6) {
                    if !depo.liste.isEmpty { ozetSatiri }
                    ForEach(depo.liste) { a in
                        Satir(depo: depo, a: a, o: depo.ozet(a), bugun: depo.bugun, secili: a.id == seciliID) { sec(a.id) }
                            .equatable()
                    }
                }
                .padding(.horizontal, 12)
            }

            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Button(action: ekle) {
                        Label("Alışkanlık ekle", systemImage: "plus")
                            .font(yazi(15, .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 42)
                            .background(.white.opacity(0.14), in: Capsule(style: .circular))
                            .contentShape(Capsule(style: .circular))
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut("n")
                    AyarMenusu(animsatici: animsatici)
                }
                DurumSatiri(depo: depo, animsatici: animsatici)
            }
            .padding(20)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var ozetSatiri: some View {
        let secili = seciliID == AnaGorunum.ozetID
        return Button { sec(AnaGorunum.ozetID) } label: {
            HStack(spacing: 4) {
                Image(systemName: "square.grid.3x3.fill").font(.system(size: 20))
                    .foregroundStyle(tema.halka).frame(width: 44, height: 48)
                Text("Yıllık özet").font(yazi(16, .semibold))
                Spacer()
            }
            .padding(.leading, 6)
            .background(.white.opacity(secili ? 0.16 : 0), in: RoundedRectangle(cornerRadius: 16))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(secili ? .isSelected : [])
    }
}

/// Yalnızca kendi verisi değişince yeniden çizilir.
struct Satir: View, Equatable {
    let depo: Depo
    let a: Aliskanlik
    let o: Ozet
    let bugun: Gun
    let secili: Bool
    let sec: () -> Void

    static func == (x: Satir, y: Satir) -> Bool {
        x.secili == y.secili && x.bugun == y.bugun && x.a == y.a && x.o == y.o
    }

    var body: some View {
        let t = Tema.al(a.renk), tamam = o.durumlar.last == .yapildi
        HStack(spacing: 4) {
            Button { depo.degistir(a.id, bugun) } label: {
                Image(systemName: tamam ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 26, weight: .regular))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(tamam ? t.yazi : t.halka, t.halka)
                    .frame(width: 44, height: 56)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tamam ? "\(a.ad), bugün yapıldı" : "\(a.ad), bugün yaptım")
            .help(tamam ? "Bugünün halkasını çıkar" : "Bugün yaptım")

            Button(action: sec) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(a.ad).font(yazi(16, .semibold)).lineLimit(1)
                        Text("Bu hafta \(o.haftaYapilan)/\(o.hedef)").font(yazi(13)).opacity(0.8)
                    }
                    Spacer(minLength: 6)
                    Text("\(o.zincir)").font(yazi(22, .bold)).monospacedDigit()
                }
                .padding(.trailing, 14)
                .frame(height: 56)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(a.ad), \(o.zincir) günlük zincir")
            .accessibilityAddTraits(secili ? .isSelected : [])
        }
        .padding(.leading, 6)
        .background(.white.opacity(secili ? 0.16 : 0), in: RoundedRectangle(cornerRadius: 16))
    }
}

// MARK: - Sağ taraf: seçili alışkanlığın sahnesi

struct Sahne: View {
    let depo: Depo
    let a: Aliskanlik
    let o: Ozet
    let bugun: Gun
    let tema: Tema
    let duzenle: () -> Void
    let sil: () -> Void
    let ozetiAc: () -> Void
    @State private var hafta: Gun?      // nil: bu hafta
    @Environment(\.accessibilityReduceMotion) private var azHareket

    private var bu: Gun { Takvim.pazartesi(bugun) }
    private var tamam: Bool { o.durumlar.last == .yapildi }

    var body: some View {
        GeometryReader { g in
            let s = min(max(min(g.size.height / 900, g.size.width / 1130), 0.62), 1.5)
            VStack(alignment: .leading, spacing: 0) {
                ust(s)
                Spacer(minLength: 12 * s)
                baslik(s)
                Spacer(minLength: 16 * s)
                haftaBolumu(s)
                Spacer(minLength: 20 * s)
                yil(s)
            }
            .padding(.horizontal, 56 * s)
            .padding(.top, 44 * s)
            .padding(.bottom, 40 * s)
            .frame(width: g.size.width, height: g.size.height)
        }
    }

    private func ust(_ s: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 20) {
            Text(a.ad).font(yazi(34 * s, .bold)).lineLimit(1).minimumScaleFactor(0.5)
            Spacer()
            Label(zamanMetni, systemImage: "bell.fill")
                .help(a.tehlikede == true ? "Yalnızca zincir tehlikedeyken telefonuna anımsatılır" : "İşaretlemezsen telefonuna anımsatılır")
            Button("Düzenle", action: duzenle)
            Button("Sil", action: sil)
        }
        .buttonStyle(.plain)
        .font(yazi(max(14, 16 * s), .medium))
    }

    private var zamanMetni: String {
        let saatler = [a.dakika, a.dakika2].compactMap { $0 }.sorted().map(saatMetni).joined(separator: " ve ")
        return a.tehlikede == true ? "Tehlikede \(saatler)" : saatler
    }

    private var mesaj: String {
        if tamam { return o.haftaTamam ? "Bu haftanın hedefi doldu. Kalan günler senin." : "Bugünün halkası takıldı." }
        if o.haftaTamam { return "Haftalık hedefin dolu, bugün dinlenebilirsin." }
        if o.zincir == 0 { return "İlk halkayı bugün tak." }
        if o.kritik { return "Bugün yapmazsan zincir kırılır." }
        return "Bu hafta \(o.bosHak) boş gün hakkın var."
    }

    private func baslik(_ s: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 24 * s) {
            Text("\(o.zincir)")
                .font(yazi(190 * s, .heavy)).monospacedDigit()
                .foregroundStyle(tema.halka)
                .contentTransition(.numericText())
                .animation(azHareket ? nil : .spring(response: 0.35, dampingFraction: 0.8), value: o.zincir)
                .lineLimit(1).fixedSize()
                .frame(height: 170 * s)
            VStack(alignment: .leading, spacing: 6 * s) {
                Text("günlük zincir").font(yazi(34 * s, .bold))
                Text(mesaj).font(yazi(20 * s, o.kritik && !o.haftaTamam ? .bold : .regular))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            Button { depo.degistir(a.id, bugun) } label: {
                HStack(spacing: 12 * s) {
                    if tamam { Image(systemName: "checkmark") }
                    Text(tamam ? "Bugün tamam" : "Bugün yaptım")
                }
                .font(yazi(24 * s, .bold))
                .foregroundStyle(tamam ? tema.halka : tema.yazi)
                .padding(.horizontal, 38 * s)
                .frame(height: 84 * s)
                .background { if !tamam { Capsule(style: .circular).fill(tema.halka) } }
                .overlay { if tamam { Capsule(style: .circular).strokeBorder(tema.halka, lineWidth: 3 * s) } }
                .contentShape(Capsule(style: .circular))
            }
            .buttonStyle(.plain)
            .fixedSize()
            .help(tamam ? "Tıklarsan bugünün halkası çıkar" : "Bugünün halkasını zincire tak")
        }
    }

    // MARK: Hafta

    private func haftaBolumu(_ s: CGFloat) -> some View {
        let p = hafta ?? bu
        let k = 19 * s, ov = ZincirCizimi.bindirme(k)
        let haller = (0..<7).map { gunHali(a, o, p + $0, bugun: bugun) }
        return VStack(alignment: .leading, spacing: 14 * s) {
            HStack(spacing: 14) {
                Text(p == bu ? "Bu hafta" : p == bu - 7 ? "Geçen hafta" : "\(metin(p, kisaTarih)) haftası")
                    .font(yazi(20 * s, .bold))
                Text("\(haller.filter { $0 == .tam }.count)/\(a.hedef(p)) gün").font(yazi(20 * s))
                Spacer()
                ok("chevron.left", "Önceki hafta", p > Takvim.pazartesi(a.baslangic), s) { hafta = p - 7 }
                ok("chevron.right", "Sonraki hafta", p < bu, s) { hafta = p + 7 >= bu ? nil : p + 7 }
            }
            ZincirCizimi(haller: haller, kalinlik: k, renk: tema.halka, zemin: tema.zemin)
                .equatable()
                .frame(height: 108 * s)
                .overlay {
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { i in
                            let g = p + i, acik = a.degisebilir(g, bugun: bugun)
                            Button { depo.degistir(a.id, g) } label: { Color.clear.contentShape(Rectangle()) }
                                .buttonStyle(.plain)
                                .disabled(!acik)
                                .accessibilityLabel("\(metin(g, uzunTarih)), \(halAdi(haller[i]))")
                                .help("\(metin(g, uzunTarih)), \(halAdi(haller[i]))")
                        }
                    }
                    .padding(.horizontal, ov / 2)
                }
            HStack(spacing: 0) {
                ForEach(0..<7, id: \.self) { i in
                    Text(gunAdlari[i])
                        .font(yazi(16 * s, p + i == bugun ? .heavy : .regular))
                        .foregroundStyle(p + i == bugun ? tema.halka : .white)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, ov / 2)
            .accessibilityHidden(true)
        }
    }

    private func ok(_ simge: String, _ ad: String, _ acik: Bool, _ s: CGFloat, _ is_: @escaping () -> Void) -> some View {
        Button(action: is_) {
            Image(systemName: simge).font(.system(size: 15 * s, weight: .bold))
                .frame(width: 34 * s, height: 34 * s)
                .background(.white.opacity(0.14), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!acik)
        .opacity(acik ? 1 : 0.35)
        .accessibilityLabel(ad)
        .help(ad)
    }

    // MARK: 52 hafta

    private func yil(_ s: CGFloat) -> some View {
        let y = yilZinciri(a, o, bugun: bugun)
        let k = 7.5 * s, sutun = 13, etiket = 70 * s
        return VStack(alignment: .leading, spacing: 14 * s) {
            HStack(alignment: .firstTextBaseline, spacing: 28 * s) {
                Text("52 haftalık zincir").font(yazi(20 * s, .bold))
                Button(action: ozetiAc) { Text("Gün gün gör").font(yazi(16 * s)).underline() }
                    .buttonStyle(.plain)
                    .help("Yıllık özeti aç")
                Spacer()
                sayi("En uzun", "\(o.enIyi) gün", s)
                sayi("Toplam", "\(a.yapilan.count) gün", s)
                sayi("Hedefi tutan", "\(y.dolan) hafta", s)
            }
            VStack(spacing: 11 * s) {
                ForEach(0..<4, id: \.self) { r in
                    HStack(spacing: 0) {
                        Text(metin(y.ilkPazartesi + r * sutun * 7, kisaTarih))
                            .font(yazi(max(11, 14 * s))).monospacedDigit()
                            .frame(width: etiket, alignment: .leading)
                        satir(Array(y.haller[(r * sutun)..<((r + 1) * sutun)]), y.ilkPazartesi + r * sutun * 7, k, s)
                    }
                }
            }
        }
    }

    private func satir(_ haller: [HalkaHali], _ ilk: Gun, _ k: CGFloat, _ s: CGFloat) -> some View {
        ZincirCizimi(haller: haller, kalinlik: k, renk: tema.halka, zemin: tema.zemin)
            .equatable()
            .frame(height: 38 * s)
            .overlay {
                GeometryReader { g in
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture(coordinateSpace: .local) { n in
                            let ov = ZincirCizimi.bindirme(k)
                            let adim: CGFloat = (g.size.width - ov) / 13
                            let i = Int((n.x - ov / 2) / adim)
                            guard (0..<13).contains(i) else { return }
                            let p = ilk + i * 7
                            if p <= bu { hafta = p == bu ? nil : p }
                        }
                }
            }
            .help("Haftayı yukarıda görmek için tıkla")
            .accessibilityLabel("\(metin(ilk, uzunTarih)) ile başlayan 13 hafta, \(haller.filter { $0 == .tam }.count) haftada hedef tuttu")
    }

    private func sayi(_ ad: String, _ deger: String, _ s: CGFloat) -> some View {
        HStack(spacing: 7 * s) {
            Text(ad)
            Text(deger).fontWeight(.bold).foregroundStyle(tema.halka)
        }
        .font(yazi(16 * s))
    }
}

// MARK: - Boş durum

struct IlkHalka: View {
    let tema: Tema
    let ekle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 34) {
            ZincirCizimi(haller: [.bekliyor, .gelecek, .gelecek, .gelecek, .gelecek, .gelecek, .gelecek],
                         kalinlik: 19, renk: tema.halka, zemin: tema.zemin)
                .frame(height: 108)
            VStack(alignment: .leading, spacing: 12) {
                Text("Neyi düzenli yapmak istiyorsun?").font(yazi(44, .heavy))
                Text("Haftada kaç gün yapacağını sen seç. Yaptığın her gün zincire bir halka takılır, işaretlemediğin günün akşamında telefonun sana anımsatır.")
                    .font(yazi(20)).lineSpacing(4).frame(maxWidth: 620, alignment: .leading)
            }
            Button(action: ekle) {
                Text("İlk alışkanlığını ekle").font(yazi(22, .bold)).foregroundStyle(tema.yazi)
                    .padding(.horizontal, 34).frame(height: 72)
                    .background(tema.halka, in: Capsule(style: .circular)).contentShape(Capsule(style: .circular))
            }
            .buttonStyle(.plain)
        }
        .padding(64)
        .frame(maxWidth: 1100, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - Ekleme ve düzenleme

struct AliskanlikFormu: View {
    let depo: Depo
    let eski: Aliskanlik?
    let bitti: (String) -> Void
    @Environment(\.dismiss) private var kapat
    @FocusState private var adOdak: Bool
    @State private var ad: String
    @State private var hedef: Int
    @State private var saat: Int
    @State private var saat2: Int?
    @State private var tehlikede: Bool
    @State private var renk: Int

    init(depo: Depo, eski: Aliskanlik?, bitti: @escaping (String) -> Void) {
        self.depo = depo
        self.eski = eski
        self.bitti = bitti
        _ad = State(initialValue: eski?.ad ?? "")
        _hedef = State(initialValue: eski?.sonHedef ?? 4)
        let dk = eski?.dakika ?? 21 * 60
        _saat = State(initialValue: dk)
        _saat2 = State(initialValue: eski?.dakika2)
        _tehlikede = State(initialValue: eski?.tehlikede ?? false)
        _renk = State(initialValue: eski?.renk ?? depo.siradakiRenk)
    }

    private var tehlikeAciklamasi: String {
        if !tehlikede { return "Kapalı: hedef dolana kadar işaretlemediğin her gün anımsatır." }
        return hedef == 7 ? "Her gün hedefinde boş hakkın yok, bu yüzden zincir sürerken yine her gün anımsatır."
            : "Boş gün hakkın bitince uyarır. Zincirin yokken anımsatmaz."
    }

    private var temizAd: String { ad.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var aciklama: String {
        if let e = eski, hedef > e.hedef(depo.bugun), e.baslangic != depo.bugun {
            return "Yeni hedef gelecek pazartesi başlar, bu haftayı etkilemez."
        }
        return hedef == 7 ? "Her gün. Bir gün atlarsan zincir kırılır."
            : "Haftada \(7 - hedef) gün boş geçebilirsin. Bir fazlası zinciri kırar."
    }

    var body: some View {
        let t = Tema.al(renk)
        VStack(alignment: .leading, spacing: 26) {
            Text(eski == nil ? "Yeni alışkanlık" : "Alışkanlığı düzenle").font(yazi(28, .heavy))

            VStack(alignment: .leading, spacing: 9) {
                Text("Ne yapacaksın?").font(yazi(16, .semibold))
                TextField("", text: $ad, prompt: Text("Örneğin: 20 sayfa kitap oku").foregroundColor(.white.opacity(0.6)))
                    .textFieldStyle(.plain)
                    .font(yazi(20))
                    .focused($adOdak)
                    .padding(.horizontal, 16).frame(height: 52)
                    .background(t.yan, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(t.halka, lineWidth: adOdak ? 2 : 0))
                    .accessibilityLabel("Ne yapacaksın?")
                    .onSubmit(kaydet)
            }

            VStack(alignment: .leading, spacing: 9) {
                Text("Haftada kaç gün?").font(yazi(16, .semibold))
                ZincirCizimi(haller: (1...7).map { $0 <= hedef ? .tam : .gelecek }, kalinlik: 9, renk: t.halka, zemin: t.zemin)
                    .frame(height: 52)
                    .overlay {
                        HStack(spacing: 0) {
                            ForEach(1...7, id: \.self) { n in
                                Button { hedef = n } label: {
                                    Text("\(n)").font(yazi(17, .bold))
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Haftada \(n) gün")
                                .accessibilityAddTraits(n == hedef ? .isSelected : [])
                            }
                        }
                        .padding(.horizontal, ZincirCizimi.bindirme(9) / 2)
                    }
                Text(aciklama).font(yazi(15)).fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("İşaretlemezsem anımsat").font(yazi(16, .semibold))
                    Spacer()
                    SaatSecici(dk: $saat)
                }
                if let ikinci = saat2 {
                    HStack {
                        Text("Bir de şu saatte").font(yazi(16, .semibold))
                        Button { saat2 = nil } label: {
                            Text("Kaldır").font(yazi(15)).underline()
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("İkinci saati kaldır")
                        Spacer()
                        SaatSecici(dk: Binding(get: { ikinci }, set: { saat2 = $0 }))
                    }
                    if ikinci == saat {
                        Text("İki saat aynı, tek anımsatıcı gelir.").font(yazi(15))
                    }
                } else {
                    Button { saat2 = saat >= 15 * 60 ? 12 * 60 : 21 * 60 } label: {
                        Label("İkinci saat ekle", systemImage: "plus").font(yazi(15, .semibold))
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: $tehlikede) {
                    Text("Yalnızca zincir tehlikedeyken anımsat").font(yazi(16, .semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .toggleStyle(.switch)
                .tint(t.halka)
                Text(tehlikeAciklamasi).font(yazi(15)).fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Text("Renk").font(yazi(16, .semibold))
                Spacer()
                ForEach(0..<Tema.hepsi.count, id: \.self) { i in
                    Button { renk = i } label: {
                        Circle().fill(Tema.al(i).zemin)
                            .overlay(Circle().strokeBorder(.white, lineWidth: i == renk ? 3 : 1).opacity(i == renk ? 1 : 0.5))
                            .frame(width: 30, height: 30).contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Tema.al(i).ad)
                    .accessibilityAddTraits(i == renk ? .isSelected : [])
                    .help(Tema.al(i).ad)
                }
            }

            HStack(spacing: 12) {
                Spacer()
                Button { kapat() } label: {
                    Text("Vazgeç").padding(.horizontal, 22).frame(height: 48).contentShape(Capsule(style: .circular))
                }
                .keyboardShortcut(.cancelAction)
                Button(action: kaydet) {
                    Text(eski == nil ? "Ekle" : "Kaydet").foregroundStyle(t.yazi)
                        .padding(.horizontal, 32).frame(height: 48)
                        .background(t.halka, in: Capsule(style: .circular)).contentShape(Capsule(style: .circular))
                }
                .keyboardShortcut(.defaultAction)
                .disabled(temizAd.isEmpty)
                .opacity(temizAd.isEmpty ? 0.45 : 1)
            }
            .buttonStyle(.plain)
            .font(yazi(17, .bold))
        }
        .padding(34)
        .frame(width: 520)
        .foregroundStyle(.white)
        .background(t.zemin)
        .environment(\.locale, Locale(identifier: "tr_TR"))
        .environment(\.colorScheme, .dark)
        .onAppear { adOdak = eski == nil }
    }

    private func kaydet() {
        guard !temizAd.isEmpty else { return }
        let dk2 = saat2 == saat ? nil : saat2
        if let e = eski {
            depo.duzenle(e.id, ad: temizAd, hedef: hedef, dakika: saat, dakika2: dk2, tehlikede: tehlikede, renk: renk)
            bitti(e.id)
        } else {
            bitti(depo.ekle(ad: temizAd, hedef: hedef, dakika: saat, dakika2: dk2, tehlikede: tehlikede, renk: renk))
        }
        kapat()
    }
}

/// Saat ve beşer dakikalık seçim; değer gece yarısından itibaren dakikadır.
struct SaatSecici: View {
    @Binding var dk: Int

    private var saat: Binding<Int> { Binding(get: { dk / 60 }, set: { dk = $0 * 60 + dk % 60 }) }
    private var dakika: Binding<Int> { Binding(get: { dk % 60 }, set: { dk = dk / 60 * 60 + $0 }) }
    /// Eskiden ara bir dakika seçildiyse o da listede kalır.
    private var dakikalar: [Int] { Set(stride(from: 0, to: 60, by: 5)).union([dk % 60]).sorted() }

    var body: some View {
        HStack {
            Picker("Saat", selection: saat) {
                ForEach(0..<24, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
            }
            .labelsHidden().controlSize(.large).fixedSize()
            Text(verbatim: ":").font(yazi(18, .bold)).fixedSize()
            Picker("Dakika", selection: dakika) {
                ForEach(dakikalar, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
            }
            .labelsHidden().controlSize(.large).fixedSize()
        }
        .fixedSize()
    }
}

// MARK: - Ayarlar ve bağlantı durumu

/// "Mac açılınca başlat" ayarı; sistemdeki gerçek durumu gösterir.
final class GirisAyari: ObservableObject {
    static let tek = GirisAyari()
    @Published private(set) var acik = SMAppService.mainApp.status == .enabled

    func ayarla(_ v: Bool) {
        do {
            if v { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch { NSLog("Zincir girişte başlatma: \(error)") }
        acik = SMAppService.mainApp.status == .enabled
        if v && !acik { SMAppService.openSystemSettingsLoginItems() }
    }
}

struct AyarMenusu: View {
    let animsatici: Animsatici
    @ObservedObject private var giris = GirisAyari.tek

    var body: some View {
        Menu {
            Toggle("Mac açılınca başlat", isOn: Binding(get: { giris.acik }, set: { giris.ayarla($0) }))
            Button("Tam ekran") { NSApp.keyWindow?.toggleFullScreen(nil) }
            Divider()
            Button("Telefona deneme gönder (3 dakika sonra gelir)") { animsatici.denemeGonder() }
            Button("Şimdi eşitle") { animsatici.simdiEsitle() }
        } label: {
            Image(systemName: "gearshape.fill").font(.system(size: 17))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .tint(.white)
        .frame(width: 42, height: 42)
        .background(.white.opacity(0.14), in: Circle())
        .accessibilityLabel("Ayarlar")
        .help("Ayarlar")
    }
}

struct DurumSatiri: View {
    @ObservedObject var depo: Depo
    @ObservedObject var animsatici: Animsatici
    @ObservedObject private var giris = GirisAyari.tek

    init(depo: Depo, animsatici: Animsatici) {
        _depo = ObservedObject(wrappedValue: depo)
        _animsatici = ObservedObject(wrappedValue: animsatici)
    }

    var body: some View {
        let sorun = depo.kayitHatasi ?? animsatici.sorun
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: sorun != nil ? "exclamationmark.triangle.fill" : "iphone")
                Text(sorun ?? (animsatici.hal == .hazir ? "Telefonuna bağlı" : "Anımsatıcılar'a bağlanıyor"))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .fontWeight(sorun != nil ? .semibold : .regular)
            if animsatici.hal == .izinYok { ayar("İzin ayarlarını aç", "com.apple.preference.security?Privacy_Reminders") }
            if animsatici.hal == .yalnizMac { ayar("iCloud ayarlarını aç", "com.apple.preferences.AppleIDPrefPane") }
            if animsatici.hal == .listeYok { dugme("Listeyi yeniden kur") { animsatici.listeyiYenidenKur() } }
            if !giris.acik { dugme("Mac açılınca başlamıyor, aç") { giris.ayarla(true) } }
        }
        .font(yazi(13))
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func dugme(_ ad: String, _ is_: @escaping () -> Void) -> some View {
        Button(action: is_) { Text(ad).underline() }.buttonStyle(.plain)
    }
    private func ayar(_ ad: String, _ yol: String) -> some View {
        dugme(ad) {
            if let u = URL(string: "x-apple.systempreferences:" + yol) { NSWorkspace.shared.open(u) }
        }
    }
}
