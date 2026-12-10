# RECON Mobile v2.0 — Motorola Edge 70 Full Native Edition (Android 16 / arm64-v8a)

Full-featured native Android port of [`togg53192-cmd/recon`](https://github.com/togg53192-cmd/recon) built specifically for the **Motorola Edge 70** (Qualcomm Snapdragon 7 Gen 4, `arm64-v8a`, Android 16 / API 36, 6.7" 120Hz pOLED) — running **all 6 OSINT engines natively on-device with zero Termux or Python required**.

## Quick Install on Moto Edge 70

Download `recon-moto-edge-70-arm64.apk` (**v2.0.0**) directly on your Moto Edge 70 and tap to install (enable **Install unknown apps** when prompted):

- **Direct APK Download (v2.0.0):** https://github.com/tremaineday2022-source/recon-moto-edge-70/raw/main/releases/recon-moto-edge-70-arm64.apk
- **Or install via ADB:**
  ```bash
  adb install -r recon-moto-edge-70-arm64.apk
  ```

- **Version:** `2.0.0` (`versionCode 2`)
- **Target ABI:** `arm64-v8a`
- **Target SDK:** Android 16 (`targetSdk 36`, `minSdk 24`)
- **Permissions:** `INTERNET` and `ACCESS_NETWORK_STATE` only (Android 16 MediaStore Scoped Storage exports straight to `Downloads/RECON/`)

## All 6 Native On-Device OSINT Engines (v2.0.0)

| # | Engine | Upstream Repo | What Runs Natively Inside the APK |
| :---: | :--- | :--- | :--- |
| 1 | **RECON Built-in** | [`togg53192-cmd/recon`](https://github.com/togg53192-cmd/recon) | 54 username APIs/platforms + 3 email checks + structured JSON metadata extraction |
| 2 | **WhatsMyName** | [`WebBreacher/WhatsMyName`](https://github.com/WebBreacher/WhatsMyName) | 691 websites (`wmn-data.json`) with 24h device caching |
| 3 | **Sherlock** | [`sherlock-project/sherlock`](https://github.com/sherlock-project/sherlock) | 481 websites (`data.json`) supporting `status_code`, `message`, `response_url`, and `regexCheck` |
| 4 | **Maigret** | [`soxoj/maigret`](https://github.com/soxoj/maigret) | 18,092-site DB (~4,967 active checkable sites) ranked by `alexaRank` with selectable depth (`Top 250` / `Top 500` / `Top 1,500` / `All ~5K`) |
| 5 | **Blackbird + Holehe** | [`antoniaci/blackbird`](https://github.com/antoniaci/blackbird) + [`megadose/holehe`](https://github.com/megadose/holehe) | Data-driven GET/POST email checks (`email-data.json` + MD5/SHA-256 hashing), WMN metadata extraction (`wmn-metadata.json`), plus WordPress/Duolingo/Firefox Accounts email checks |
| 6 | **SpiderFoot Passive** | [`smicallef/spiderfoot`](https://github.com/smicallef/spiderfoot) | DNS-over-HTTPS (`A`/`MX`/`NS`/`TXT`/`SPF`/`DMARC`), RDAP/WHOIS (domain & IP), IP Geo/ASN (`ipwho.is`), `crt.sh` cert transparency subdomains, Wayback Machine snapshots, XposedOrNot free email breach lookup, Phone E.164 analysis, plus optional **HIBP** & **Hunter.io** API keys via in-app Key button |

## Security Hardening Over Upstream
- Strict `validateTarget()` blocking path traversal, glob wildcards, shell metacharacters, and leading `-` flags.
- No unauthenticated `0.0.0.0:8420` HTTP server or wildcard CORS in the Android app.
- Native Flutter widgets (eliminates inline `onclick` XSS) and `http://`/`https://`-only URL launching.
- Strict TLS enabled by default (optional toggle in UI).

## Optional Termux Companion Script
For desktop-only SpiderFoot active modules or Python CLI usage inside Termux (F-Droid):
```bash
curl -sLO https://github.com/tremaineday2022-source/recon-moto-edge-70/raw/main/scripts/install_termux.sh && bash install_termux.sh
```

## Building From Source
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64
```
