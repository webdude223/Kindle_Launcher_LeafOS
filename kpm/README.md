# Leaf OS on Kindle Package Manager

Experimental package for a jailbroken Paperwhite 4 running KindleHF. KPM is a package manager for Kindle homebrew. This catalog is published directly by the Leaf project.

**Already use the USB version of Leaf?** Keep it and use the [USB update instructions](../README.md#install-or-update). The KPM package will stop if it detects that installation.

## Before installing

- Start with working KPM and Kindle scriptlets. Install KOReader separately at `/mnt/us/koreader`. Leaf uses its rendering and device libraries. This installer checks the files directly so it can work with USB-installed KOReader without replacing it.
- Keep your PIN if you have one and skip this build. Back up your books and any existing Leaf data. The package has passed simulated tests. It still needs testing on hardware.
- Read the [package notes](package/README.md) for device behavior and licensing. Only add repositories you trust. Kindle packages can run scripts on your device.

## Install from the Leaf catalog

Run these commands one at a time in a Kindle shell with KPM installed.

```sh
/var/local/kmc/bin/kpm add-repo https://raw.githubusercontent.com/webdude223/Kindle_Launcher_LeafOS/main/kpm/manifest.json
/var/local/kmc/bin/kpm update
/var/local/kmc/bin/kpm install leafos
```

Open **Leaf** from the Kindle library. Copy DRM-free books over USB to `documents/Leaf/`. From a page, tap the top, open the chevron and choose **Return to Kindle** before using USB or changing packages.

To uninstall, exit Leaf and run `/var/local/kmc/bin/kpm uninstall leafos`. Your books, saved progress and personal images remain on the device.

[Catalog](manifest.json) · [Install package](packages/leafos/artifacts/leafos_0.4.0_kindlehf.kpkg) · [SHA-256](SHA256SUMS)

## Development

Run `python3 kpm/build.py` and `python3 kpm/test_install.py` with Python 3.12 from the project root. The build reads the full ZIP after verifying its checksum. It keeps application files in the KPM package directory and personal data in the usual Leaf folders. KPM scripts are under GPLv3. The reader remains under AGPLv3. See [credits](package/README.md).
