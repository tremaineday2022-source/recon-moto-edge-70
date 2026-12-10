# RECON Mobile — Motorola Edge 70 Edition (Android 16 / arm64-v8a)

Native Android port of [`togg53192-cmd/recon`](https://github.com/togg53192-cmd/recon) built specifically for the **Motorola Edge 70** (Qualcomm Snapdragon 7 Gen 4, `arm64-v8a`, Android 16 / API 36, 6.7" 120Hz pOLED), plus a hardened Termux companion installer for optional Python CLI OSINT tools.

## Quick Install on Moto Edge 70

### Option 1: Standalone Android APK (Recommended)
Download `recon-moto-edge-70-arm64.apk` from the [**Releases**](https://github.com/tremaineday2022-source/recon-moto-edge-70/raw/main/releases/recon-moto-edge-70-arm64.apk) page directly on your Moto Edge 70 and tap to install (enable **Install unknown apps** when prompted), or install via ADB:

```bash
adb install -r recon-moto-edge-70-arm64.apk
```

- **Target ABI:** `arm64-v8a`
- **Target SDK:** Android 16 (`targetSdk 36`, `minSdk 24`)
- **Permissions:** `INTERNET` and `ACCESS_NETWORK_STATE` only (uses Android 16 MediaStore Scoped Storage to save reports into `Downloads/RECON/`)

### Option 2: Full Python RECON + External CLI Tools via Termux
Install **Termux** from F-Droid, then run [`scripts/install_termux.sh`](scripts/install_termux.sh):

```bash
bash scripts/install_termux.sh
```

This installs Python `recon`, `aiohttp`, and optionally `maigret`, `sherlock-project`, `holehe`, `antoniaci/blackbird`, and `smicallef/spiderfoot`, while hardening `server.py` to bind `127.0.0.1:8420`.

## Integrated GitHub Repositories

| Repository | Role | License | Status |
| :--- | :--- | :--- | :--- |
| [`togg53192-cmd/recon`](https://github.com/togg53192-cmd/recon) | Core OSINT Aggregator (54 built-in + 3 email checks) | None specified | Active |
| [`WebBreacher/WhatsMyName`](https://github.com/WebBreacher/WhatsMyName) | 691-site username dataset (`wmn-data.json`) | Other | Archived Nov 2026 (live in APK) |
| [`antoniaci/blackbird`](https://github.com/antoniaci/blackbird) | 600+ site username/email checker (formerly `p1ngul1n0/blackbird`) | None specified | Active (Termux) |
| [`smicallef/spiderfoot`](https://github.com/smicallef/spiderfoot) | 200+ OSINT modules (`v4.0`) | MIT | Active (Termux) |
| [`soxoj/maigret`](https://github.com/soxoj/maigret) | Up to 6K site username dossier (`v0.6.7`) | MIT | Active (Termux) |
| [`sherlock-project/sherlock`](https://github.com/sherlock-project/sherlock) | 400+ site username hunter (`v0.16.2`) | MIT | Active (Termux) |
| [`megadose/holehe`](https://github.com/megadose/holehe) | Email registration checker | GPL-3.0 | Active (Termux) |

## Security Hardening Over Upstream
- Strict target validation (`validateTarget`) blocking path traversal, glob wildcards, shell characters, and leading flags.
- No unauthenticated `0.0.0.0:8420` HTTP server or wildcard CORS in the Android app.
- Native Flutter widgets (eliminates inline `onclick` XSS) and `http://`/`https://`-only URL launching.
- Strict TLS enabled by default (optional toggle in UI).

## Building From Source

```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64
```

See [docs/RECON_MOTO_EDGE_70_REPORT.md](docs/RECON_MOTO_EDGE_70_REPORT.md) for the full repository analysis and build report.
