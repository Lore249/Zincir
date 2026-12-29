# Zincir

Haftalık hedefli bir alışkanlık takip uygulaması. macOS için, SwiftUI ile yazıldı.

Her alışkanlık için haftada kaç gün yapacağını seçersin. Yaptığın her gün zincire bir halka ekler. O gün işaretlemezsen Apple Anımsatıcılar üzerinden iPhone'una bildirim gelir.

![Zincir ekranı](ekran/zincir.png)

## Özellikler

- **Esnek zincir:** Haftada 4 gün seçtiysen 3 gün boş geçebilirsin. Bir fazlası zinciri kırar. Boş gün hakkı her pazartesi yenilenir.
- **Telefona anımsatma:** Listede yalnızca o günün anımsatıcısı durur ve iCloud ile telefona gider. Bir kez yazıldıktan sonra Mac uyusa da bildirim gelir.
- **İki yönlü eşitleme:** Telefonda "tamamlandı" yaptığın anımsatıcı zincire işlenir. Sildiğin anımsatıcı o gün geri gelmez.
- **İkinci saat ve sessiz mod:** Günde iki kez ya da yalnızca zincir tehlikedeyken anımsatabilir.
- **Yıllık özet:** Zincir kırılsa da yaptığın bütün günler gün gün görünür.
- **Hafif:** Arka planda sayaç çalışmaz. Dış kütüphane kullanmaz.

![Yıllık özet](ekran/yillik-ozet.png)

## Kurulum

Gerekenler: macOS 13 ya da üstü ve Apple Komut Satırı Araçları (`xcode-select --install`).

1. Depoyu indir.
2. `Kur.command` dosyasına çift tıkla. Uygulama derlenir, `~/Applications` klasörüne kurulur ve açılır.
3. Anımsatıcılar iznini ver.

Bildirimlerin telefona gelmesi için Mac'te ve iPhone'da aynı iCloud hesabında Anımsatıcılar açık olmalı.

## Kod yapısı

| Dosya | Görevi |
|---|---|
| `kaynak/Cekirdek.swift` | Zincir kuralı, yıllık sayım, anımsatıcı planı |
| `kaynak/Depo.swift` | Kaydetme ve okuma (JSON) |
| `kaynak/Karar.swift` | Eşitlemede neyin yazılıp silineceği |
| `kaynak/Animsatici.swift` | EventKit ile Anımsatıcılar eşitlemesi |
| `kaynak/Arayuz.swift` | Ana ekran ve formlar |
| `kaynak/Ozet.swift` | Yıllık özet |
| `kaynak/Tema.swift` | Renkler ve halka çizimi |
| `kaynak/main.swift` | Pencere, menü çubuğu, başlangıç |
| `kaynak/Onizleme.swift` | Kurulumda çizilen örnek ekranlar |

## Testler

```sh
swiftc -O -swift-version 5 -parse-as-library kaynak/Cekirdek.swift testler/CekirdekTest.swift -o /tmp/zincir-test1 && /tmp/zincir-test1
swiftc -O -swift-version 5 -parse-as-library kaynak/Cekirdek.swift kaynak/Karar.swift testler/EsitlemeTest.swift -o /tmp/zincir-test2 && /tmp/zincir-test2
```

İkinci test telefonu, iCloud gecikmesini ve uyuyup uyanan bir Mac'i canlandırır.

## Esin kaynağı

Fikir, Barış Özcan'ın [Zinciri Kırma](https://www.youtube.com/watch?v=th1rp8_S0k8) videosundan geliyor. Bu, onunla bağlantısı olmayan kişisel bir projedir.
