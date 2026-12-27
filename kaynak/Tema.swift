import SwiftUI

/// Her alışkanlık bütün ekranı kendi rengine boyar: zemin koyu ve doygun, halkalar aynı rengin açığı.
struct Tema {
    let ad: String
    let zemin: Color
    let yan: Color       // sol sütun
    let halka: Color
    let yazi: Color      // halka renginin üstündeki yazı

    private init(_ ad: String, _ zemin: UInt32, _ yan: UInt32, _ halka: UInt32, _ yazi: UInt32) {
        self.ad = ad
        self.zemin = Color(onalti: zemin)
        self.yan = Color(onalti: yan)
        self.halka = Color(onalti: halka)
        self.yazi = Color(onalti: yazi)
    }

    static let hepsi = [
        Tema("Kiremit", 0xAE3F1B, 0x8A2F12, 0xFFD6A0, 0x4A1505),
        Tema("Çam", 0x0E5E59, 0x094845, 0xA4F0D8, 0x03302D),
        Tema("Çivit", 0x3F3BA6, 0x302C86, 0xCFCBFF, 0x18154F),
        Tema("Vişne", 0x98234F, 0x78183C, 0xFFC4D6, 0x430A20),
        Tema("Yaprak", 0x37691F, 0x295216, 0xD8F29B, 0x162F09),
        Tema("Deniz", 0x135A9E, 0x0D467D, 0xB4DFFF, 0x05264A),
    ]
    /// Yıllık özet: alışkanlık renkleri üstünde ayrı ayrı okunsun diye hiçbirine ait olmayan zemin.
    static let gece = Tema("Gece", 0x343653, 0x26283F, 0xFFE2AC, 0x26283F)
    static func al(_ i: Int) -> Tema { hepsi[((i % hepsi.count) + hepsi.count) % hepsi.count] }
}

extension Color {
    init(onalti h: UInt32) {
        self.init(red: Double(h >> 16 & 255) / 255, green: Double(h >> 8 & 255) / 255, blue: Double(h & 255) / 255)
    }
}

/// Birbirine geçen halkalar. Tek Canvas çizimi: halka sayısı kadar görünüm oluşturmaz.
struct ZincirCizimi: View, Equatable {
    let haller: [HalkaHali]
    let kalinlik: CGFloat
    let renk: Color
    let zemin: Color

    /// Komşu iki halkanın üst üste bindiği genişlik.
    static func bindirme(_ k: CGFloat) -> CGFloat { k * 3 }

    var body: some View {
        Canvas { c, boy in
            let n = haller.count
            guard n > 0 else { return }
            let k = kalinlik, ov = Self.bindirme(k)
            let adim = (boy.width - ov) / CGFloat(n), orta = boy.height / 2

            func dolu(_ h: HalkaHali) -> Bool { h == .tam || h == .yarim }
            func yol(_ i: Int, pay: CGFloat) -> Path {
                let r = CGRect(x: CGFloat(i) * adim, y: 0, width: adim + ov, height: boy.height).insetBy(dx: pay, dy: pay)
                return Path(roundedRect: r, cornerRadius: min(r.width, r.height) / 2, style: .circular)
            }
            func halka(_ g: GraphicsContext, _ i: Int) {
                let y = yol(i, pay: k / 2)
                g.stroke(y, with: .color(zemin), lineWidth: k * 1.55)
                g.stroke(y, with: .color(haller[i] == .tam ? renk : renk.opacity(0.5)), lineWidth: k)
            }

            for i in 0..<n {
                let x = CGFloat(i) * adim
                switch haller[i] {
                case .tam, .yarim:
                    halka(c, i)
                case .kirik:
                    // Ortasından kopmuş halka: iki yarım arasında boşluk.
                    var g = c
                    let w = (adim + ov) * 0.36
                    var kes = Path(CGRect(x: x, y: 0, width: w, height: boy.height))
                    kes.addRect(CGRect(x: x + adim + ov - w, y: 0, width: w, height: boy.height))
                    g.clip(to: kes)
                    g.stroke(yol(i, pay: k / 2), with: .color(renk.opacity(0.8)), lineWidth: k)
                case .bekliyor:
                    let w = max(1.5, k * 0.3)
                    c.stroke(yol(i, pay: w), with: .color(renk),
                             style: StrokeStyle(lineWidth: w, lineCap: .round, dash: [w * 2.6, w * 2.6]))
                case .bos:
                    // Boş gün zinciri koparmaz: halkaların arasından ince bir ip geçer.
                    let son = i == n - 1 || haller[i + 1] == .bos
                    var ip = Path()
                    ip.move(to: CGPoint(x: i == 0 ? 0 : x + ov, y: orta))
                    ip.addLine(to: CGPoint(x: x + adim + (son ? ov : 0), y: orta))
                    c.stroke(ip, with: .color(renk.opacity(0.55)), lineWidth: max(1.5, k * 0.28))
                case .gelecek:
                    let w = max(1, k * 0.16)
                    c.stroke(yol(i, pay: w + k * 0.2), with: .color(renk.opacity(0.32)), lineWidth: w)
                case .yok:
                    let r = max(1.5, k * 0.2)
                    c.fill(Path(ellipseIn: CGRect(x: x + (adim + ov) / 2 - r, y: orta - r, width: r * 2, height: r * 2)),
                           with: .color(renk.opacity(0.3)))
                }
            }
            // Örgü: sonraki halka öncekinin üstünden geçti; üst yarıda öncekini öne al.
            for i in 0..<(n - 1) where dolu(haller[i]) && dolu(haller[i + 1]) {
                var g = c
                // Tam noktaya yuvarla: kırpma kenarında ince çizgi kalmasın.
                g.clip(to: Path(CGRect(x: (CGFloat(i + 1) * adim - k).rounded(), y: 0, width: (ov + 2 * k).rounded(), height: orta.rounded())))
                halka(g, i)
            }
        }
    }
}
