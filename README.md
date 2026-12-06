# DisplayLab – M1 Edition

<img src="docs/icon.png" width="128" align="right">

App nativa macOS (Swift + SwiftUI) per analizzare e gestire display esterni, con focus sulla qualità del rendering HiDPI/Retina su una TV collegata a un MacBook Air M1.

> Funzione sperimentale principale: **Retina 5K Simulation** – risoluzione logica 2560×1440, rendering 5120×2880, ridotta alla nativa del pannello. È supersampling: **non equivale a un pannello 5K**, e l'app lo dichiara.

## Stato

| Fase | Contenuto | Stato |
|---|---|---|
| 1 | Analisi di fattibilità ([docs/FASE1-Fattibilita.md](docs/FASE1-Fattibilita.md)) | ✅ |
| 2 | Progetto Xcode, interfaccia SwiftUI con sidebar, icona | ✅ |
| 3 | Display Manager (sola lettura) e verifica delle modalità del Retina Lab | ✅ |
| 4 | Cambio di modalità sicuro (conferma, timeout, ripristino) per le modalità offerte da macOS | ✅ |
| 4b | 5K Simulation tramite display virtuale (API privata `CGVirtualDisplay`, caricata a runtime) | ✅ da verificare sul Mac |
| 5 | Text Quality Lab, Display Test, Motion Test | ⏳ |
| 6 | Test reali sulla TV | ⏳ |
| 7 | Correzioni e ottimizzazione | ⏳ |

Le sezioni non ancora implementate sono indicate come tali nell'app: nessun risultato è simulato.

**Sicurezza del cambio di modalità:** solo modalità elencate da macOS; modifica valida solo per la sessione (`kCGConfigureForSession`, annullata al logout); conferma entro 15 s, altrimenti ripristino automatico con `CGRestorePermanentDisplayConfiguration`; ripristino all'avvio dopo un crash; ripristino all'uscita (attivo di default); pulsante "Ripristina originale" e scorciatoia ⌥⌘0.

## Scaricare l'app

Ogni push su `main` viene compilato da GitHub Actions su macOS. L'ultima build è nella release **latest** del repository:

1. Scarica `DisplayLab.zip` ed estrailo.
2. Apri `DisplayLab.app`. L'app non è firmata da Apple: la prima volta macOS la blocca. Vai in **Impostazioni di Sistema → Privacy e sicurezza** e premi **Apri comunque**.

## Compilare in locale

Richiede Xcode 16+ e [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```bash
brew install xcodegen
xcodegen generate
open DisplayLab.xcodeproj
```

Il progetto Xcode già generato è incluso anche nella release (`DisplayLab-Xcode-project.zip`).

## API usate

Solo API pubbliche in questa versione: CoreGraphics (`CGGetOnlineDisplayList`, `CGDisplayCopyAllDisplayModes` con `kCGDisplayShowDuplicateLowResolutionModes`, `CGDisplayRegisterReconfigurationCallback`…), AppKit (`NSScreen`), `sysctl`.
API privata usata solo dalla Retina 5K Simulation: `CGVirtualDisplay` (CoreGraphics), caricata con `NSClassFromString` in `DisplayLab/Private/VirtualDisplayBridge.m`. Se un aggiornamento di macOS la rimuove, l'app si apre comunque e la funzione risulta non disponibile.
