# Fase 1 – Analisi di fattibilità

## Configurazione di riferimento
MacBook Air M1 · macOS 26 Tahoe · TV 4K (3840×2160) · adattatore USB-C → HDMI.

## Retina 5K Simulation (2560×1440 → 5120×2880 → 3840×2160)
Su un pannello 4K macOS su Apple Silicon offre normalmente la modalità ridimensionata "2560×1440" renderizzata a 5120×2880 e ridotta dal Mac alla nativa.
È quindi raggiungibile con **API pubbliche** (`CGDisplayCopyAllDisplayModes` + `kCGDisplayShowDuplicateLowResolutionModes`, `CGConfigureDisplayWithDisplayMode` con `.forSession`).
La densità effettiva è 1,5 pixel fisici per punto (un vero pannello 5K a 27" ne ha 2): il risultato è supersampling, non risoluzione aggiuntiva.
DisplayLab verifica la presenza della modalità sul display reale prima di proporla.

| Pannello | 2560×1440 HiDPI | Metodo |
|---|---|---|
| 4K | Offerta da macOS (da verificare) | API pubbliche |
| 1440p / 1080p | Non offerta | Display virtuale (API privata `CGVirtualDisplay`) |

## API pubbliche
CoreGraphics (elenco display, modalità, flag nativo/predefinito da IOGraphicsTypes, cambio modalità per sessione, callback di riconfigurazione, tabelle gamma), AppKit `NSScreen` (scala, FPS, EDR, colore), CoreText, Metal, `NSView.displayLink`.

## API private (usate solo se indispensabili, isolate e dichiarate)
`CGVirtualDisplay` (HiDPI personalizzato), SkyLight `CGS*` (modalità nascoste), `IOAVService*` (DDC/CI su Apple Silicon), lettura EDID dal registro IOKit.
Esclusi: override in `/Library/Displays` (root, permanenti, ignorati su Apple Silicon).

## Limiti
- Un solo display esterno sul MacBook Air M1; uscita massima 6K60.
- Adattatori HDMI 2.0: 4K60 spesso con crominanza 4:2:0 o 4:2:2 → testo colorato impastato, indipendentemente dallo scaling.
- Elaborazione della TV (nitidezza, overscan): usare la modalità PC/Gioco.
- Niente antialiasing subpixel su macOS moderno.
- DDC/CI: raro sulle TV e spesso non inoltrato dagli adattatori → funzione opzionale.
- API private → distribuzione fuori dal Mac App Store, senza sandbox.

## Sicurezza
- Solo `kCGConfigureForSession` (annullato al logout), mai `kCGConfigurePermanently`.
- Configurazione originale salvata prima di ogni cambio, pulsante "Restore Original Settings".
- Solo modalità elencate da macOS e utilizzabili per il desktop.
- Conferma con timeout di 15 s sullo schermo del MacBook, ripristino automatico.
- Ripristino all'avvio dopo un crash; il display virtuale si chiude da solo quando l'app termina.
- Nessun privilegio di root, nessun file di sistema modificato.
