import SwiftUI

private let ayAdlari = ["Ocak", "Şubat", "Mart", "Nisan", "Mayıs", "Haziran",
                        "Temmuz", "Ağustos", "Eylül", "Ekim", "Kasım", "Aralık"]

private let haftaEtiketi: [String] = ["Pzt", "", "Çar", "", "Cum", "", "Paz"]

/// Bir yılın gün kareleri. Aynı tondaki kareler tek yolda toplanır: 365 gün en çok 7 çizimle biter.
struct GunKareleri: View, Equatable {
    static let gelecek: UInt8 = 5

    let ilkGun: Gun
    let tonlar: [UInt8]     // 0 boş, 1...4 az → çok, 5 henüz gelmedi
    let bugun: Gun
    let adim: CGFloat
    let renk: Color

    static func sutun(_ g: Gun, ilkGun: Gun) -> Int { (g - Takvim.pazartesi(ilkGun)) / 7 }
    static func opaklik(_ ton: UInt8) -> Double { [0.11, 0.36, 0.56, 0.78, 1, 0.045][Int(ton)] }

    var body: some View {
        Canvas { c, _ in
            let kutu = adim * 0.82, kose = adim * 0.2
            var yollar = [Path](repeating: Path(), count: 6)
            var bugunku: Path?
            for i in tonlar.indices {
                let g = ilkGun + i
                let r = CGRect(x: CGFloat(Self.sutun(g, ilkGun: ilkGun)) * adim,
                               y: CGFloat(Takvim.haftaIci(g)) * adim, width: kutu, height: kutu)
                yollar[Int(tonlar[i])].addRoundedRect(in: r, cornerSize: CGSize(width: kose, height: kose))
                if g == bugun { bugunku = Path(roundedRect: r.insetBy(dx: 0.75, dy: 0.75), cornerRadius: kose) }
            }
            for t in 0..<6 { c.fill(yollar[t], with: .color(renk.opacity(Self.opaklik(UInt8(t))))) }
            if let bugunku { c.stroke(bugunku, with: .color(.white), lineWidth: 1.5) }
        }
        .frame(width: 54 * adim, height: 7 * adim, alignment: .leading)
    }
}

/// Kareler, ay ve gün adları, üstüne gelinen günün açıklaması. Fare hareketi yalnızca bu görünümü yeniler.
struct YilHaritasi: View {
    let ozet: YilOzeti
    let tonlar: [UInt8]
    let bugun: Gun
    let adim: CGFloat
    let renk: Color
    let s: CGFloat
    let bosMetin: String
    let gunMetni: (Gun) -> String
    @State private var uzerinde: Gun?

    static func kenar(_ s: CGFloat) -> CGFloat { 40 * s }

    var body: some View {
        VStack(alignment: .leading, spacing: 7 * s) {
            ZStack(alignment: .topLeading) {
                ForEach(0..<12, id: \.self) { ay in
                    Text(ayAdlari[ay].prefix(3))
                        .offset(x: CGFloat(GunKareleri.sutun(ozet.aylar[ay] + 6, ilkGun: ozet.ilkGun)) * adim)
                }
            }
            .padding(.leading, Self.kenar(s))
            .frame(height: 18 * s, alignment: .topLeading)
            HStack(alignment: .top, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(0..<7, id: \.self) { i in
                        Text(haftaEtiketi[i]).frame(height: adim)
                    }
                }
                .frame(width: Self.kenar(s), alignment: .leading)
                GunKareleri(ilkGun: ozet.ilkGun, tonlar: tonlar, bugun: bugun, adim: adim, renk: renk)
                    .equatable()
                    .contentShape(Rectangle())
                    .onContinuousHover { f in
                        var yeni: Gun?
                        if case .active(let n) = f, n.x >= 0, n.y >= 0, n.y < 7 * adim {
                            let g = Takvim.pazartesi(ozet.ilkGun) + Int(n.x / adim) * 7 + Int(n.y / adim)
                            if g >= ozet.ilkGun && g < ozet.ilkGun + tonlar.count && g <= bugun { yeni = g }
                        }
                        if yeni != uzerinde { uzerinde = yeni }
                    }
                    .accessibilityElement()
                    .accessibilityLabel(bosMetin)
            }
            .accessibilityElement(children: .contain)
            Text(uzerinde.map(gunMetni) ?? bosMetin)
                .font(yazi(max(12, 15 * s))).lineLimit(1)
                .padding(.leading, Self.kenar(s))
        }
        .font(yazi(max(10, 13 * s)))
    }
}

struct YillikOzet: View {
    @ObservedObject var depo: Depo
    let tema: Tema
    let sec: (String) -> Void
    @State private var secilenYil: Int?

    private var buYil: Int { Takvim.yil(depo.bugun) }
    private var ilkYil: Int { depo.liste.map { Takvim.yil($0.baslangic) }.min() ?? buYil }

    var body: some View {
        let yil = secilenYil ?? buYil
        let o = yilOzeti(depo.liste, yil: yil)
        GeometryReader { g in
            let s = min(max(min(g.size.height / 900, g.size.width / 1130), 0.62), 1.5)
            let pay = 56 * s
            // 53 veya 54 sütun her zaman genişliğe sığar.
            let adim = ((g.size.width - 2 * pay - YilHaritasi.kenar(s)) / 54).rounded(.down)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 40 * s) {
                    ust(yil, s)
                    toplam(o, s)
                    VStack(alignment: .leading, spacing: 14 * s) {
                        YilHaritasi(ozet: o, tonlar: tonlar(o, enCok: max(1, o.enCok)), bugun: depo.bugun, adim: adim,
                                    renk: tema.halka, s: s,
                                    bosMetin: "Bir günün üstüne gel, o gün ne yaptığını gör.", gunMetni: gunMetni)
                        if o.enCok > 1 { gosterge(s).padding(.leading, YilHaritasi.kenar(s)) }
                    }
                    ForEach(depo.liste) { a in tek(a, yil, adim, s) }
                }
                .padding(.horizontal, pay)
                .padding(.top, 44 * s)
                .padding(.bottom, 48 * s)
            }
        }
    }

    private func ust(_ yil: Int, _ s: CGFloat) -> some View {
        HStack(spacing: 14 * s) {
            Text("Yıllık özet").font(yazi(34 * s, .bold))
            Spacer()
            ok("chevron.left", "Önceki yıl", yil > ilkYil, s) { secilenYil = yil - 1 }
            Text(String(yil)).font(yazi(24 * s, .bold)).monospacedDigit()
            ok("chevron.right", "Sonraki yıl", yil < buYil, s) { secilenYil = yil + 1 == buYil ? nil : yil + 1 }
        }
    }

    private func ok(_ simge: String, _ ad: String, _ acik: Bool, _ s: CGFloat, _ is_: @escaping () -> Void) -> some View {
        Button(action: is_) {
            Image(systemName: simge).font(.system(size: 15 * s, weight: .bold))
                .frame(width: 34 * s, height: 34 * s)
                .background(.white.opacity(0.14), in: Circle()).contentShape(Circle())
        }
        .buttonStyle(.plain).disabled(!acik).opacity(acik ? 1 : 0.35)
        .accessibilityLabel(ad).help(ad)
    }

    private func toplam(_ o: YilOzeti, _ s: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 22 * s) {
            Text("\(o.aktifGun)").font(yazi(120 * s, .heavy)).monospacedDigit().foregroundStyle(tema.halka)
                .fixedSize().frame(height: 104 * s)
            VStack(alignment: .leading, spacing: 5 * s) {
                Text("gün boş geçmedi").font(yazi(30 * s, .bold))
                Text(toplamMetni(o))
                    .font(yazi(19 * s)).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func toplamMetni(_ o: YilOzeti) -> String {
        guard let ay = o.enDoluAy else { return "Bu yıl henüz halka takmadın." }
        return "Bu yıl toplam \(o.toplam) halka taktın, en dolu ayın \(ayAdlari[ay])."
    }

    private func gosterge(_ s: CGFloat) -> some View {
        HStack(spacing: 5 * s) {
            Text("Az")
            ForEach([0, 1, 2, 3, 4], id: \.self) { t in
                RoundedRectangle(cornerRadius: 3 * s).fill(tema.halka.opacity(GunKareleri.opaklik(UInt8(t))))
                    .frame(width: 14 * s, height: 14 * s)
            }
            Text("Çok")
        }
        .font(yazi(max(11, 14 * s)))
        .accessibilityHidden(true)
    }

    private func tek(_ a: Aliskanlik, _ yil: Int, _ adim: CGFloat, _ s: CGFloat) -> some View {
        let o = yilOzeti([a], yil: yil)
        let bugun = depo.bugun
        return VStack(alignment: .leading, spacing: 12 * s) {
            HStack(alignment: .firstTextBaseline, spacing: 14 * s) {
                Button { sec(a.id) } label: { Text(a.ad).font(yazi(22 * s, .bold)).lineLimit(1) }
                    .buttonStyle(.plain).help("Zincirini aç")
                Text("\(o.toplam) gün").font(yazi(22 * s, .bold)).foregroundStyle(Tema.al(a.renk).halka)
            }
            YilHaritasi(ozet: o, tonlar: tonlar(o, enCok: 1), bugun: bugun, adim: adim, renk: Tema.al(a.renk).halka, s: s,
                        bosMetin: "\(yil) yılında \(o.toplam) gün yaptın.") { g in
                "\(metin(g, uzunTarih)): \(a.yapilan.contains(g) ? "yaptın" : g < a.baslangic ? "henüz başlamamıştın" : "yapmadın")"
            }
        }
    }

    private func tonlar(_ o: YilOzeti, enCok: Int) -> [UInt8] {
        o.sayilar.enumerated().map { i, n in
            if o.ilkGun + i > depo.bugun { return GunKareleri.gelecek }
            return UInt8(min(4, (n * 4 + enCok - 1) / enCok))
        }
    }

    private func gunMetni(_ g: Gun) -> String {
        let yapilan = depo.liste.filter { $0.yapilan.contains(g) }.map(\.ad)
        return "\(metin(g, uzunTarih)): \(yapilan.isEmpty ? "boş gün" : yapilan.joined(separator: ", "))"
    }
}
