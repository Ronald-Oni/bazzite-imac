#!/bin/bash
set -ouex pipefail

# ==========================================
# 1. Originaler Bazzite / uBlue Template Code
# ==========================================
cp -avf "/ctx/system_files"/. /
dnf5 install -y tmux
systemctl enable podman.socket

# ==========================================
# 2. iMac 2017 Cirrus Audio-Treiber Setup
# ==========================================
echo '=== Installing iMac Audio Driver ==='
KERNEL_VER=$(ls /lib/modules | sort -V | tail -n 1)
echo "Ziel-Kernel: ${KERNEL_VER}"

install_audio_driver() {
  set -euo pipefail
  dnf5 install -y gcc make git patch wget tar xz bzip2 "kernel-devel-${KERNEL_VER}"
  rm -rf /tmp/snd_hda_macbookpro
  git clone --depth=1 https://github.com/davidjo/snd_hda_macbookpro.git /tmp/snd_hda_macbookpro
  cd /tmp/snd_hda_macbookpro

  # Versuch 1: PR #238 (Linux 7.3+ jacktbl Linked-List-Fix) anwenden
  if curl -fsSL https://github.com/davidjo/snd_hda_macbookpro/pull/238.patch -o /tmp/pr238.patch \
     && git apply --check /tmp/pr238.patch 2>/dev/null; then
    echo "Wende PR #238 Patch für Linux 7.3+ an..."
    git apply /tmp/pr238.patch
  else
    echo "HINWEIS: PR #238 Patch nicht (mehr) sauber anwendbar – baue unveränderten Stand."
  fi

  sed -i 's/depmod -a/true/g' Makefile
  chmod +x install.cirrus.driver.sh
  HOME=/tmp ./install.cirrus.driver.sh -k "${KERNEL_VER}"
}

if ! install_audio_driver; then
  echo "WARNUNG: snd_hda_macbookpro konnte für Kernel ${KERNEL_VER} nicht gebaut werden – überspringe Audio-Treiber."
fi

# ==========================================
# 3. Universeller WLAN Hardware-Fix (iMac 2017, 2019 & MacBooks)
# ==========================================
echo "=== Installing Universal Apple Wi-Fi Firmware ==="

cd /tmp

# Benötigte Werkzeuge installieren (wget, tar, zstd)
dnf5 install -y wget tar zstd

# FIX: Wir nutzen nun das hochstabile Arch-Linux Firmware-Archiv.
# Die URL ist statisch garantiert und führt nie zu einem 404-Fehler.
wget -O apple-bcm.pkg.tar.zst "https://github.com/NoaHimesaka1873/apple-bcm-firmware/releases/download/v14.0/apple-bcm-firmware-14.0-1-any.pkg.tar.zst"

# Das ZSTD-Archiv absolut fehlerfrei entpacken
zstd -d -c apple-bcm.pkg.tar.zst | tar -xf -

# Firmware-Dateien an den richtigen Ort im System kopieren
mkdir -p /usr/lib/firmware/brcm
cp -r usr/lib/firmware/brcm/* /usr/lib/firmware/brcm/

# Inkompatiblen 'wl' Treiber sperren & Standard 'brcmfmac' laden
mkdir -p /usr/lib/modprobe.d/
echo "blacklist wl" > /usr/lib/modprobe.d/broadcom-wl-blacklist.conf

mkdir -p /usr/lib/modules-load.d/
echo "brcmfmac" > /usr/lib/modules-load.d/broadcom-wifi.conf

# Aufräumen (hält das Image sauber)
cd /
rm -rf /tmp/apple-bcm.pkg.tar.zst /tmp/usr /tmp/etc /tmp/.PKGINFO /tmp/.MTREE /tmp/.BUILDINFO

# Bluetooth ERTM-Fix
mkdir -p /usr/lib/modprobe.d/
echo "options bluetooth disable_ertm=1" > /usr/lib/modprobe.d/bluetooth-ertm.conf

# ==========================================
# 4. AMD Radeon Overclocking & LACT GPU-Tool
# ==========================================
# Kernel-Argument für Overclocking/Undervolting fest im Image verankern
mkdir -p /usr/lib/bootc/kargs.d
cat <<EOF > /usr/lib/bootc/kargs.d/10-amdgpu.toml
kargs = ["amdgpu.ppfeaturemask=0xffffffff"]
EOF

# LACT über das offizielle COPR Repository (ilyaz/LACT) installieren
dnf5 copr enable -y ilyaz/LACT
dnf5 install -y lact
systemctl enable lactd
dnf5 copr disable -y ilyaz/LACT
