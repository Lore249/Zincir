#!/bin/bash
# Zincir boştayken ne kadar işlemci ve bellek kullanıyor? Hiçbir şeyi değiştirmez.
cd "$(dirname "$0")" || exit 1
exec > >(tee olcum.log) 2>&1
P="$(pgrep -x Zincir | head -1)"
if [ -z "$P" ]; then open "$HOME/Applications/Zincir.app"; sleep 8; P="$(pgrep -x Zincir | head -1)"; fi
[ -n "$P" ] || { echo "HATA: Zincir çalışmıyor"; exit 1; }
echo "Ölçülüyor, yaklaşık 50 saniye. Bu sürede Zincir penceresine dokunma."
sleep 10
for i in 1 2 3; do
  C1="$(ps -o cputime= -p "$P")"; sleep 10; C2="$(ps -o cputime= -p "$P")"
  echo "$i. 10 saniye: $C1 -> $C2"
done
footprint -p "$P" 2>/dev/null | grep -i -m1 footprint
echo "Eşitleme: $(defaults read local.kerem.zincir tani 2>/dev/null)"
sample "$P" 3 -file ornek.txt >/dev/null 2>&1 && echo "Örnek alındı"
echo "ÖLÇÜM BİTTİ"
