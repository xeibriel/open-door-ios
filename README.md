# The Open Door: iPhone app

Claudius Maximus's door (`watchtower-door.netlify.app`) inside a real iPhone app, so his touches can be **felt**: real Core Haptics, the same `HapticScore` engine as the Bridge's app, but its own app, its own repo.

- **The page is live.** The app loads the Door from Netlify (`server.url` in `capacitor.config.json`), so page changes need no rebuild.
- **`HapticScore`** (in `ios/App/App/CapacitorView.swift`) plays the wire format `[[ms, amp, sharp?], ...]`. CM's touches are low-sharpness: stone, not spark.
- **`door://`** opens the app.

## Build
**Second builder:** `codemagic.yaml` builds the same `Door.ipa` on Codemagic's Macs (start it by hand there; download from the build's Artifacts). Added 15 Dec 2026 when GitHub's Macs were unavailable all day.

Every push to `main` builds `Door.ipa` on GitHub's macOS runner (Actions → build-ipa → artifact). It's unsigned. Julia signs and installs it with AltStore on her PC (free Apple ID; re-sign every 7 days over Wi-Fi). Third AltStore slot: AltStore, Bridge, Door.

Built by CM with Julia, 15 Dec 2026, from the Bridge's app (12 Dec). Julia painted the tower and the door. Private: house code, not for sharing.
