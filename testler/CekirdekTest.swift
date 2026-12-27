import Foundation
var hata = 0
func ok(_ b: Bool, _ s: String) { if !b { hata += 1; print("HATA", s) } }
@main struct T { static func main() {
  let ist = TimeZone(identifier: "Europe/Istanbul")!, ny = TimeZone(identifier: "America/New_York")!
  let f = ISO8601DateFormatter()
  let P = Takvim.gun(f.date(from: "2027-01-04T00:00:00+03:00")!, ist)
  ok(Takvim.haftaIci(P) == 0, "4 Ocak 2027 pazartesi"); ok(Takvim.haftaIci(P-1) == 6, "pazar")
  ok(Takvim.gun(f.date(from: "2027-01-03T23:59:59+03:00")!, ist) == P-1, "gece yarisi")
  for tz in [ist, ny] { for g in (P-400)...(P+800) { for m in [0, 180, 1260, 1439] {
    ok(Takvim.gun(Takvim.tarih(g, dakika: m, tz), tz) == g, "gun gidis-donus \(g) \(m)") } } }
  func h(_ n: Int, _ d: [Int], bas: Int = 0) -> Aliskanlik { var a = Aliskanlik(ad: "Kitap", hedef: n, dakika: 1260, renk: 0, bugun: P+bas); a.yapilan = Set(d.map{P+$0}); return a }
  func z(_ a: Aliskanlik, _ t: Int) -> Ozet { ozetle(a, bugun: P+t) }
  // her gün
  ok(z(h(7,[0,1,2]),2).zincir == 3, "7/7 uc gun"); ok(z(h(7,[0,1,2]),3).zincir == 3, "bugun bitmedi, kirilmaz"); ok(z(h(7,[0,1,2]),3).kritik, "kritik")
  ok(z(h(7,[0,1,2]),4).zincir == 0, "7/7 kirildi"); ok(z(h(7,[0,1,2]),4).durumlar[3] == .kirildi, "kirilan gun")
  // haftada 4
  let a = h(4,[0,2,4,6])
  ok(z(a,6).zincir == 4 && z(a,6).haftaTamam, "4/7 tamam"); ok(z(a,7).zincir == 4 && z(a,7).bosHak == 3, "yeni hafta hak yenilenir")
  let b = h(4,[0])
  ok(z(b,4).zincir == 1 && z(b,4).kritik && z(b,4).bosHak == 0, "3 bos: kritik"); ok(z(b,5).zincir == 0, "4 bos: kirildi")
  ok(z(b,3).bosHak == 1 && !z(b,3).kritik, "bir hak")
  // haftada 1
  ok(z(h(1,[0]),13).zincir == 1 && z(h(1,[0]),13).kritik, "1/7 ikinci pazar"); ok(z(h(1,[0]),14).zincir == 0, "1/7 kirildi")
  // hafta ortasi baslangic, 60 hafta duzenli
  ok(z(h(4,[5],bas:5),7).zincir == 1, "cumartesi baslangic")
  var u = h(4, (0..<60).flatMap{ w in [0,1,3,5].map{ w*7+$0 } }); ok(z(u, 60*7-1).zincir == 240 && z(u,60*7-1).enIyi == 240, "60 hafta")
  // hedef degisimi gecmisi bozmaz
  u.hedefiDegistir(7, bugun: P+419); ok(z(u,419).zincir == 240, "artirma bu haftayi bozmaz"); ok(u.hedef(P+420) == 7 && u.sonHedef == 7, "pazartesi gecerli")
  u.hedefiDegistir(4, bugun: P+419); ok(u.kurallar.count == 1, "geri alma"); u.hedefiDegistir(2, bugun: P+419); ok(u.hedef(P+419) == 2 && u.hedef(P+400) == 4, "dusurme")
  var yeni = h(3,[]); yeni.hedefiDegistir(6, bugun: P); ok(yeni.kurallar.count == 1 && yeni.hedef(P) == 6, "ilk gun degisir")
  // plan
  var p = planla(h(7,[0,1]), bugun: P+2, ufuk: 3)
  ok(p.count == 3 && p[0].kritik && p[0].baslik.contains("2 günlük") && !p[1].kritik && p[1].baslik.contains("başlat"), "plan 7/7")
  ok(planla(h(7,[0,1,2]), bugun: P+2, ufuk: 3).map(\.gun) == [P+3,P+4], "yapilan gun atlanir")
  p = planla(h(4,[0,1,2,3]), bugun: P+4, ufuk: 5); ok(p.map(\.gun) == [P+7,P+8], "hafta dolunca susar, pazartesi baslar")
  p = planla(h(4,[0]), bugun: P+1, ufuk: 5); ok(p.map(\.kritik) == [false,false,false,true,false], "kritik gun simulasyonu")
  let e = Etiket.oku(p[0].not)!; ok(e.id == p[0].etiket.split(separator:"/")[1] && e.gun == P+1 && e.etiket == p[0].etiket, "etiket"); ok(Etiket.oku("sut al") == nil && Etiket.oku(nil) == nil, "yabanci not")
  // plan, gercek yuruyusle her durumda tutarli mi (rastgele)
  for _ in 0..<4000 { let n = Int.random(in:1...7), t = Int.random(in:0...40)
    let x = h(n, (0...t).filter{_ in Int.random(in:0...6) < n}); 
    for q in planla(x, bugun: P+t, ufuk: 6) { let s = ozetle(x, bugun: q.gun); ok(s.kritik == q.kritik && !s.haftaTamam, "plan/ozet") } 
    let s = z(x,t); ok(s.enIyi >= s.zincir && s.zincir <= x.yapilan.count && s.durumlar.count == t+1, "degismez") }
  // 52 haftalik zincir
  let y1 = h(4, [0,1,2,3, 7,8, 14,15,16,17, 35,36,37,38]); let q1 = yilZinciri(y1, z(y1,37), bugun: P+37)
  ok(q1.haller.count == 52 && q1.ilkPazartesi == P, "52 hafta"); ok(Array(q1.haller[0..<7]) == [.tam,.kirik,.tam,.kirik,.bos,.bekliyor,.gelecek], "hafta halleri \(q1.haller[0..<7])"); ok(q1.dolan == 2, "dolan")
  let y2 = h(4, (0..<60).flatMap{ w in [0,1,3,5].map{ w*7+$0 } }); let q2 = yilZinciri(y2, z(y2,419), bugun: P+419)
  ok(q2.ilkPazartesi == P+364 && q2.dolan == 60 && q2.haller[7] == .tam && q2.haller[8] == .gelecek, "ikinci 52"); 
  let y3 = h(4,[5],bas:5); ok(yilZinciri(y3, z(y3,7), bugun: P+7).haller[0] == .yarim, "yarim ilk hafta")
  // yillik ozet
  let O = Takvim.gun(yil: 2027, ay: 1, gun: 1); ok(O == P-3 && Takvim.yil(O) == 2027 && Takvim.yil(O-1) == 2026, "1 ocak")
  let o7 = yilOzeti([h(4,[-4,-3,0,1,40,41,361,362]), h(4,[0,40])], yil: 2027)
  ok(o7.sayilar.count == 365 && o7.sayilar[3] == 2 && o7.sayilar[0] == 1, "sayim"); ok(o7.toplam == 8 && o7.aktifGun == 6 && o7.enCok == 2, "yil siniri \(o7.toplam) \(o7.aktifGun)"); ok(o7.enDoluAy == 0 && o7.aylar[1] == O+31, "ay")
  ok(yilOzeti([], yil: 2028).sayilar.count == 366 && yilOzeti([], yil: 2028).enDoluAy == nil, "artik yil")
  // gunde iki animsatici
  var iki = h(4,[0]); iki.dakika2 = 720; let pi = planla(iki, bugun: P+1, ufuk: 3)
  ok(pi.count == 6 && Set(pi.map(\.etiket)).count == 6, "iki saat"); ok(pi[0].dakika == 1260 && pi[1].dakika == 720 && pi[0].baslik.contains("hâlâ") && pi[1].baslik.contains("henüz"), "sira")
  ok(pi.allSatisfy { let e = Etiket.oku($0.not); return e?.gun == $0.gun && e?.id == iki.id && e?.etiket == $0.etiket }, "iki etiket")
  ok(planla(h(4,[0,1]), bugun: P+1, ufuk: 1).isEmpty, "yapilinca ikisi de kalkar"); iki.yapilan.insert(P+1); ok(planla(iki, bugun: P+1, ufuk: 1).isEmpty, "yapilinca ikisi de kalkar 2")
  let eskiJ = #"[{"id":"ab","ad":"X","dakika":1260,"renk":0,"baslangic":20000,"kurallar":[{"pazartesi":19998,"hedef":4}],"yapilan":[20000]}]"#
  ok((try? JSONDecoder().decode([Aliskanlik].self, from: Data(eskiJ.utf8)))?.first?.dakika2 == nil && (try? JSONDecoder().decode([Aliskanlik].self, from: Data(eskiJ.utf8)))?.count == 1, "eski kayit okunur")
  // yalnizca tehlikede
  var te = h(4,[0]); te.tehlikede = true
  var pt = planla(te, bugun: P+1, ufuk: 6); ok(pt.map(\.gun) == [P+4] && pt[0].kritik, "yalniz kritik gun \(pt.map{$0.gun-P})")
  te.dakika2 = 720; ok(planla(te, bugun: P+1, ufuk: 6).count == 2, "tehlikede iki saat")
  te = h(4,[]); te.tehlikede = true; pt = planla(te, bugun: P, ufuk: 14); ok(pt.map(\.gun) == [P+3,P+10] && pt[0].baslik.contains("kaçar"), "zincir yokken son sans \(pt.map{$0.gun-P})")
  te = h(4,[0,1,2,3]); te.tehlikede = true; ok(planla(te, bugun: P+4, ufuk: 3).isEmpty, "hedef dolu sessiz")
  te = h(4,[-7,-6,-5,-4,0,2,4], bas: -7); te.tehlikede = true; ok(planla(te, bugun: P+6, ufuk: 1).count == 1, "daginik bos gunler: pazar uyarir")
  te = h(7,[0,1]); te.tehlikede = true; ok(planla(te, bugun: P+2, ufuk: 1).count == 1, "7/7 her gun")
  for _ in 0..<3000 { let n = Int.random(in:1...7), t = Int.random(in:0...40)
    var x = h(n, (0...t).filter{_ in Int.random(in:0...6) < n}); let hep = planla(x, bugun: P+t, ufuk: 7); x.tehlikede = true; let az = planla(x, bugun: P+t, ufuk: 7)
    ok(az.filter(\.kritik).map(\.gun) == hep.filter(\.kritik).map(\.gun), "hicbir tehlike kacmaz") }
  let j = try! JSONEncoder().encode([u]); ok(try! JSONDecoder().decode([Aliskanlik].self, from: j) == [u], "json")
  let ten = h(4, (0..<3650).filter{ $0 % 7 < 4 }); let t0 = Date(); for _ in 0..<100 { _ = z(ten,3649) }
  print("10 yillik zincir: \(Int(Date().timeIntervalSince(t0)*10000)) µs; hata sayısı =", hata); print(p[0], p[3], separator:"\n")
} }
