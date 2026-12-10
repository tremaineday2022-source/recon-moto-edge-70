#!/data/data/com.termux/files/usr/bin/bash
# RECON Full-Stack Companion Installer for Android Termux (Moto Edge 70 / arm64-v8a / Android 16)
# Installs Python RECON + optional Blackbird, Maigret, Sherlock, Holehe, SpiderFoot.
#
# Usage inside Termux (install Termux from F-Droid, NOT Google Play):
#   bash install_termux.sh

set -euo pipefail

INSTALL_DIR="$HOME/recon"
RAW_URL="https://raw.githubusercontent.com/togg53192-cmd/recon/main"

echo ""
echo "============================================================"
echo "  RECON - Android Termux Installer (Moto Edge 70 / arm64)"
echo "============================================================"
echo ""

echo "[*] Updating Termux packages..."
pkg update -y && pkg upgrade -y

echo "[*] Installing Python, Git, and native build deps (libxml2/libxslt for lxml)..."
pkg install -y python git clang libxml2 libxslt libffi openssl rust

echo "[*] Cloning / updating togg53192-cmd/recon -> $INSTALL_DIR"
if [ -d "$INSTALL_DIR/.git" ]; then
  git -C "$INSTALL_DIR" pull --ff-only
else
  git clone https://github.com/togg53192-cmd/recon.git "$INSTALL_DIR"
fi

cd "$INSTALL_DIR"

echo "[*] Installing core Python dependency (aiohttp)..."
python -m pip install --upgrade pip wheel
python -m pip install --upgrade aiohttp

read -r -p "Install Maigret + Sherlock + Holehe via pip? [Y/n] " ans
if [[ -z "${ans:-}" || "$ans" =~ ^[Yy] ]]; then
  python -m pip install --upgrade maigret sherlock-project holehe
fi

read -r -p "Clone Blackbird (antoniaci/blackbird)? [Y/n] " ans_bb
if [[ -z "${ans_bb:-}" || "$ans_bb" =~ ^[Yy] ]]; then
  if [ -d "$INSTALL_DIR/blackbird/.git" ]; then
    git -C "$INSTALL_DIR/blackbird" pull --ff-only
  else
    git clone https://github.com/antoniaci/blackbird.git "$INSTALL_DIR/blackbird"
  fi
  python -m pip install -r "$INSTALL_DIR/blackbird/requirements.txt" || true
fi

read -r -p "Clone SpiderFoot (smicallef/spiderfoot)? [y/N] " ans_sf
if [[ "${ans_sf:-}" =~ ^[Yy] ]]; then
  # Pre-install Termux python-lxml if available to avoid slow compilation
  pkg install -y python-lxml 2>/dev/null || python -m pip install lxml
  if [ -d "$INSTALL_DIR/spiderfoot/.git" ]; then
    git -C "$INSTALL_DIR/spiderfoot" pull --ff-only
  else
    git clone https://github.com/smicallef/spiderfoot.git "$INSTALL_DIR/spiderfoot"
  fi
  grep -iv '^lxml' "$INSTALL_DIR/spiderfoot/requirements.txt" > /tmp/sf_req.txt
  python -m pip install -r /tmp/sf_req.txt || true
  rm -f /tmp/sf_req.txt
fi

# Security hardening: bind server.py to localhost (127.0.0.1) instead of 0.0.0.0 on mobile networks
if grep -q 'HTTPServer(("0.0.0.0", PORT)' "$INSTALL_DIR/server.py"; then
  echo "[*] Hardening server.py: binding to 127.0.0.1 instead of 0.0.0.0..."
  sed -i 's/HTTPServer(("0.0.0.0", PORT)/HTTPServer(("127.0.0.1", PORT)/g' "$INSTALL_DIR/server.py"
fi

# Create convenience launchers in Termux PATH
PREFIX_BIN="${PREFIX:-/data/data/com.termux/files/usr}/bin"
cat > "$PREFIX_BIN/recon" <<EOF
#!/data/data/com.termux/files/usr/bin/bash
exec python "$INSTALL_DIR/recon.py" "\$@"
EOF
chmod +x "$PREFIX_BIN/recon"

cat > "$PREFIX_BIN/recon-web" <<EOF
#!/data/data/com.termux/files/usr/bin/bash
echo "Starting RECON Web UI at http://127.0.0.1:8420"
termux-open-url http://127.0.0.1:8420 2>/dev/null || true
exec python "$INSTALL_DIR/server.py"
EOF
chmod +x "$PREFIX_BIN/recon-web"

echo ""
echo "============================================================"
echo "  RECON Termux setup complete!"
echo "  CLI mode:    recon <username>"
echo "  Web UI mode: recon-web  (then open http://127.0.0.1:8420)"
echo "============================================================"
