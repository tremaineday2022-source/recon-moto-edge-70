# RECON — GitHub Repositories Intelligence & Motorola Edge 70 Android Build

## 1. Primary Repository Overview: `togg53192-cmd/recon`

| Field | Value |
| :--- | :--- |
| **Repository** | `togg53192-cmd/recon` (`https://github.com/togg53192-cmd/recon`) |
| **Description** | OSINT aggregator using publicly available tools and external tools (optional) like Blackbird, Sherlock to give the best result |
| **Primary Languages** | Python (89.9 KB), PowerShell (10.3 KB), Batchfile (1.4 KB) |
| **Stats** | 63 Stars · 13 Forks · 1 Open Issue · 0 PRs · 29 Commits |
| **Default Branch** | `main` (HEAD `c3a4e2c`, last pushed 2026-03-28) |
| **License** | **None specified** (no `LICENSE` file in repository) |
| **Local Clone** | [recon](file:///home/antigravity/recon) |

### Repository File Inventory

| File | Size | Purpose |
| :--- | :--- | :--- |
| [recon_engine.py](file:///home/antigravity/recon/recon_engine.py) | 55.4 KB (1,109 lines) | Core async OSINT engine: 54 built-in platforms, 3 email platforms, WhatsMyName DB fetcher/scanner, 5 external CLI runners (Blackbird, SpiderFoot, Maigret, Sherlock, Holehe), input type detector, variant generator, deduplicator, cross-reference links. |
| [server.py](file:///home/antigravity/recon/server.py) | 29.2 KB (582 lines) | Local Python `HTTPServer` on port `8420` serving an embedded dark-mode HTML/JS Web UI and 3 JSON API routes (`/api/status`, `/api/scan`, `/api/progress`). |
| [recon.py](file:///home/antigravity/recon/recon.py) | 5.2 KB (123 lines) | CLI frontend supporting `--skip-wmn`, `--skip-external`, `--web`, `--install-tools`; exports `recon_<username>.json`. |
| [install.ps1](file:///home/antigravity/recon/install.ps1) | 10.3 KB (233 lines) | Windows PowerShell installer (v2.2) downloading files to `%USERPROFILE%\recon`, installing `aiohttp` + optional tools, and adding `recon` / `recon-web` to `PATH`. |
| [setup_and_run.bat](file:///home/antigravity/recon/setup_and_run.bat) | 1.4 KB (60 lines) | Windows batch script to install dependencies, clone Blackbird/SpiderFoot, and launch `server.py`. |
| [README.md](file:///home/antigravity/recon/README.md) | 2.6 KB | Setup, usage, tool integration table, and environment variables (`BLACKBIRD_PATH`, `SPIDERFOOT_PATH`). |

---

## 2. Architecture & Scanning Pipeline

```mermaid
flowchart TD
    Input["User Input (Username / Email / Phone / URL / IP)"] --> Detect["detect_input_type()"]
    Detect --> P1["Phase 1: Built-in Checks (54 Platforms + 3 Email Checks)"]
    P1 --> P2["Phase 2: WhatsMyName DB (691 sites cached 24h)"]
    P2 --> P3["Phase 3: External Subprocess Tools"]
    P3 --> BB["Blackbird (username/email)"]
    P3 --> SF["SpiderFoot (sfp_accounts / email modules)"]
    P3 --> MG["Maigret (username)"]
    P3 --> SH["Sherlock (username)"]
    P3 --> HO["Holehe (email only)"]
    BB & SF & MG & SH & HO --> P4["Phase 4: Deduplication (+10% boost up to 99%) & Ranking"]
    P4 --> Out["Report: Found / Not Found / Errors / 12 Variants / 18 Cross-Ref Links / JSON+CSV+TXT"]
```

### Built-in Platform Coverage (54 Username + 3 Email Platforms)

- **Developer (11):** GitHub (API + 12 metadata fields), GitLab (API), Bitbucket (API), Dev.to (API), Hugging Face (API), Replit, CodePen, npm, PyPI, Kaggle, plus GitHub Email search.
- **Social (10):** Reddit (API + karma), Bluesky (API + follower/post counts), Tumblr (API), Twitter/X, Instagram, TikTok, Pinterest, VK, Mastodon, Snapchat (`text_present`).
- **Content (8):** Imgur (API), Kick (API), YouTube, Medium, Substack, SoundCloud, Last.fm, Bandcamp, plus Spotify email signup check.
- **Creative (6):** Behance, Dribbble, DeviantArt, ArtStation (JSON API), Unsplash, Flickr.
- **Gaming (5):** Chess.com (API), Lichess (API), Roblox (Signup validation API), MyAnimeList, Steam (`text_absent`).
- **Commerce (5):** Patreon, BuyMeACoffee, Etsy, Fiverr, eBay (`text_absent`).
- **Forums (4):** HackerNews (Firebase JSON API), Disqus (API), Letterboxd, ProductHunt.
- **Identity (4):** Gravatar (JSON API + MD5 email check), Linktree, About.me, WordPress.
- **Security & Messaging (2):** Keybase (API), Telegram (`text_present`).

### Key Algorithms
- **Deduplication & Confidence Boosting:** Normalizes platform names (`lower().replace(" ", "").replace(".", "")`). Multi-source confirmations add `+10%` confidence (capped at `99%`), concatenate sources (`recon+whatsmyname`), and keep whichever result extracted richer metadata.
- **Username Variant Generator:** Produces up to 12 variants via separator swaps (`""`, `_`, `.`, `-`), trailing digit stripping (1–4 digits), prefix toggles (`real`, `the`, `official`, `its`, `iam`, `im`, `not`, `_`), and suffix stripping (`xo`, `xx`, `x`, `irl`).
- **Cross-Reference Links (18):** WhatsMyName, DigitalFootprint, Epieos, breach.vip, search.0t.rocks, OSINT Framework, ASINT Collection, SpiderFoot, Blackbird, Maigret, Google (exact & social), Yandex, Wayback Machine, WhitePages, PeekYou, HaveIBeenPwned, IPLocation.

---

## 3. Upstream & Integrated GitHub Repositories (Full Catalog)

All external GitHub repositories referenced or invoked by `togg53192-cmd/recon` (verified live via GitHub API on 2026-12-10):

| Repository | Stars / Forks | Language | License | Latest / Status | How RECON Integrates It | Android / Moto Edge 70 Support |
| :--- | :---: | :--- | :--- | :--- | :--- | :--- |
| [`togg53192-cmd/recon`](https://github.com/togg53192-cmd/recon) | 63 / 13 | Python / PS1 | None | Active (2026-03-28) | Core aggregator, CLI & Web UI (`:8420`) | **Native APK built** + Termux script |
| [`WebBreacher/WhatsMyName`](https://github.com/WebBreacher/WhatsMyName) | 3,078 / 511 | JSON Dataset | Other | **Archived Nov 2026** (691 final sites) | Downloads `wmn-data.json` (cached 24h) | **Built natively into APK** (live HTTP 200 + 24h cache) |
| [`antoniaci/blackbird`](https://github.com/antoniaci/blackbird) *(formerly `p1ngul1n0/blackbird`)* | 10,467 / 1,537 | Python | None | Active (2026-11-03) | `python blackbird.py --username/--email X --csv --no-update` | Optional via Termux companion script |
| [`smicallef/spiderfoot`](https://github.com/smicallef/spiderfoot) | 25,383 / 4,243 | Python | MIT | `v4.0` (pushed 2026-04-13) | `python sf.py -s X -m sfp_accounts -o tab -H -n` | Optional via Termux (needs `python-lxml`) |
| [`soxoj/maigret`](https://github.com/soxoj/maigret) | 41,791 / 3,423 | Python | MIT | `v0.6.7` (2026-11-21, 6K sites) | `maigret X --json simple -o out.json` | Optional via Termux (`pip install maigret`) |
| [`sherlock-project/sherlock`](https://github.com/sherlock-project/sherlock) | 122,267 / 13,853 | Python | MIT | `v0.16.2` (2026-09-08) | `sherlock X --timeout 10 --print-found` | Optional via Termux (`pip install sherlock-project`) |
| [`megadose/holehe`](https://github.com/megadose/holehe) | 15,961 / 2,062 | Python | GPL-3.0 | Active (2024-09-10) | `holehe <email> --no-color` | Optional via Termux (`pip install holehe`) |

> [!NOTE]
> Two important upstream changes discovered during live collection:
> 1. **`WebBreacher/WhatsMyName`** was archived in November 2026 with a final dataset of 691 sites (`wmn-data.json` remains live at HTTP 200).
> 2. **`p1ngul1n0/blackbird`** redirected/renamed to **`antoniaci/blackbird`**; our Android app and Termux script reference the updated repository URL.

---

## 4. Security Findings (Open GitHub Issue #1) & Fixes Applied in Our Build

Issue `#1` on `togg53192-cmd/recon` (opened 2026-11-10) documented 4 security concerns in the upstream Python codebase:

1. **Unauthenticated `0.0.0.0:8420` bind + `Access-Control-Allow-Origin: *`** in `server.py` (allows any LAN host or visited webpage to trigger scans and read local paths via `/api/status`).
2. **Unescaped glob pattern in Blackbird output parsing** (`*{username}*.csv` / `*.json` in `recon_engine.py`).
3. **Reflected inline `onclick` XSS** in variant chips in `server.py` (only escapes `& < >`, not quotes).
4. **Unvalidated Maigret output path** (`CACHE_DIR / f"maigret_{username}.json"` could escape cache dir with crafted paths like `x/../../evil`), plus `ssl=False` on HTTP checks and hardcoded public API keys for Imgur/Tumblr/Disqus.

### Security Improvements Built Into Our Android Port & Termux Script
- **Native Android APK:** Runs entirely in-process (no open HTTP server port), enforces [`validateTarget()`](file:///home/antigravity/recon_android/lib/engine/recon_engine.dart#L173-L194) blocking traversal/globs/control chars/leading hyphens, uses native widgets (zero HTML/JS XSS surface), enables **Strict TLS by default**, restricts URL launching to `http://`/`https://` only, and fixes `extractNested()` so Gravatar list-index paths (`entry.0.displayName`) extract properly.
- **Termux Script ([install_termux.sh](file:///home/antigravity/recon/install_termux.sh)):** Automatically patches `server.py` to bind `127.0.0.1:8420` instead of `0.0.0.0:8420`.

---

## 5. Motorola Edge 70 Target Profile & Built Android App

### Device Specifications Verified
| Spec | Motorola Edge 70 |
| :--- | :--- |
| **Chipset / CPU** | Qualcomm SM7750-AB Snapdragon 7 Gen 4 (4 nm) · Octa-core (1×2.8 GHz Cortex-720, 4×2.4 GHz Cortex-720, 3×1.8 GHz Cortex-520) |
| **ABI / Architecture** | `arm64-v8a` (64-bit ARMv9) |
| **GPU** | Adreno 722 |
| **OS / API Level** | **Android 16 (API 36)** with Hello UI |
| **Display** | 6.7" 1.5K pOLED (1220 × 2712, 20:9, ~446 ppi, 120 Hz) |
| **RAM / Storage** | 8 GB / 12 GB LPDDR5X · 256 GB / 512 GB UFS 3.1 |

### Compiled Native Android APK (Ready to Sideload)

| Property | Verified Value |
| :--- | :--- |
| **APK Path** | [recon-moto-edge-70-arm64.apk](file:///home/antigravity/recon-moto-edge-70-arm64.apk) |
| **Source Project** | [recon_android](file:///home/antigravity/recon_android) |
| **Package ID** | `com.recon.osint.recon_android` (`RECON` v1.0.0) |
| **Target Architecture** | `arm64-v8a` (native AOT release build for Snapdragon 7 Gen 4) |
| **SDK Levels** | `compileSdk 36` · `targetSdk 36` (Android 16) · `minSdk 24` |
| **Permissions** | `INTERNET`, `ACCESS_NETWORK_STATE` only (Scoped Storage MediaStore export needs zero storage permissions) |
| **File Size** | `17.1 MB` |
| **SHA-256** | `9d82aa9efb19ee3a35f91cc2f5ca566b0d2c070e8e637297fd5c4d7a96b66f47` |
| **Signature Verification** | `apksigner verify` passed (APK Signature Scheme v2) |
| **Quality Checks** | `flutter analyze`: 0 issues · `flutter test`: 9/9 tests passed |

### What Is Included Inside the APK
- **OLED-optimized dark UI** (`#06060B` pure dark canvas for the Moto Edge 70 120Hz pOLED screen).
- **Full built-in engine:** All 54 platforms + 3 email platforms (with RFC 1321 MD5 Gravatar hashing) + live **WhatsMyName (691 sites)** with 24h device cache + mid-scan cancel button.
- **6 interactive tabs:** `FOUND` (category filters + High/Med/Low probability + metadata chips), `NOT FOUND`, `VARIANTS` (one-tap rescan), `OSINT TOOLS` (18 external links), `EXPORT` (saves directly to `Downloads/RECON/` via Android 16 MediaStore + Share Sheet + Copy JSON), and `REPOS (7)` (built-in catalog of all GitHub repositories).

---

## 6. Installation Instructions for Your Moto Edge 70

### Option A: Install the Standalone Native APK (Recommended)
1. Copy [recon-moto-edge-70-arm64.apk](file:///home/antigravity/recon-moto-edge-70-arm64.apk) to your Moto Edge 70 (USB-C, Google Drive, or ADB).
2. **Via USB / ADB:**
   ```bash
   adb install -r recon-moto-edge-70-arm64.apk
   ```
3. **Directly on phone:** Open the APK in the Motorola **Files** app → allow **Install unknown apps** when prompted → tap **Install**.

### Option B: Run Full Python RECON + External CLI Tools via Termux
If you also want the optional desktop Python subprocess tools (**Blackbird**, **Maigret**, **Sherlock**, **Holehe**, **SpiderFoot**) on your Moto Edge 70:
1. Install **Termux** from **F-Droid** (do not use the outdated Google Play build).
2. Copy and run [install_termux.sh](file:///home/antigravity/recon/install_termux.sh) inside Termux:
   ```bash
   bash install_termux.sh
   ```
3. Launch RECON in Termux:
   - CLI scan: `recon <username>`
   - Hardened local Web UI: `recon-web` → opens `http://127.0.0.1:8420` in Chrome on your Moto Edge 70.
