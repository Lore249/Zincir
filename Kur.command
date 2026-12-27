#!/bin/bash
# Zincir'i bu Mac'te derler, ~/Applications içine kurar ve açar.
cd "$(dirname "$0")" || exit 1
exec > >(tee kurulum.log) 2>&1
if ! xcode-select -p >/dev/null 2>&1; then
  echo "Apple geliştirici araçları gerekli. Açılan pencerede Yükle'ye bas, bitince bu dosyayı yeniden çalıştır."
  xcode-select --install
  exit 1
fi
set -e
echo "macOS $(sw_vers -productVersion), $(swiftc --version 2>/dev/null | head -1)"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
A="$T/Zincir.app/Contents"
mkdir -p "$A/MacOS" "$A/Resources"
echo "Derleniyor..."
swiftc -O -wmo -swift-version 5 -target "$(uname -m)-apple-macos13.0" kaynak/*.swift -o "$A/MacOS/Zincir"
strip -x "$A/MacOS/Zincir"
cp kaynak/Info.plist "$A/Info.plist"
cp kaynak/Zincir.icns "$A/Resources/Zincir.icns"
xattr -cr "$T/Zincir.app"
codesign --force --sign - "$T/Zincir.app"
echo "Örnek verili önizleme çiziliyor..."
"$A/MacOS/Zincir" --onizleme "$PWD/onizleme" || echo "önizleme çizilemedi"
pkill -x Zincir && sleep 1 || true
mkdir -p "$HOME/Applications"
rm -rf "$HOME/Applications/Zincir.app"
mv "$T/Zincir.app" "$HOME/Applications/"
echo "Boyut: $(du -sh "$HOME/Applications/Zincir.app" | cut -f1)"
open "$HOME/Applications/Zincir.app"
echo "Anımsatıcılar izni sorulursa izin ver. 25 saniye ölçüm yapılıyor..."
sleep 20
P="$(pgrep -x Zincir || true)"
if [ -n "$P" ]; then
  C1="$(ps -o cputime= -p "$P")"; sleep 10; C2="$(ps -o cputime= -p "$P")"
  echo "Boşta 10 saniyede işlemci süresi: $C1 -> $C2"
  ps -o rss= -p "$P" | awk '{printf "Yerleşik bellek: %.0f MB\n",$1/1024}'
  footprint -p "$P" 2>/dev/null | grep -i -m1 footprint || true
  echo "Anımsatıcılar: $(defaults read local.kerem.zincir tani 2>/dev/null | cat)"
else echo "HATA: uygulama açılmadı"; fi
echo "KURULUM BİTTİ"
