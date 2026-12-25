# evkiraathanesi

Ev Kıraathanesi: macOS için çevrimdışı, 3B kıraathane oyunları. Swift, SwiftUI ve SceneKit ile yazıldı.

- **Pişti:** 1'e 1 veya 4 kişilik; 51, 101, 151 ya da 201 puanda biter.
- **101 Okey:** yardımlı veya yardımsız, katlamalı seçeneğiyle.
- **Kantin:** kazandıkça marka toplanır, çay ve simit gibi şeyler alınır. Gerçek para yoktur.

## Kurulum

macOS 13 veya üstü ve Xcode komut satırı araçları gerekir (`xcode-select --install`).

```bash
./build.sh             # build/EvKiraathanesi.app üretir
./build.sh --install   # derler ve /Applications klasörüne kurar
./build.sh --test      # kural testlerini çalıştırır
```

## Web sürümü

`web/` klasöründe Pişti'nin Three.js sürümü vardır:

```bash
cd web
npm install
npm run build
```

## Sesler

Masa seslerinin kaynakları `Resources/Sounds/KAYNAKLAR.txt` dosyasındadır. Konuşmalar ElevenLabs ile üretilmiştir.
