# Leaf OS

**Open your Kindle. Get back to your book.**

Leaf OS is a free, open-source reading app for the six-inch Kindle Paperwhite 4. Open **Leaf** from the Kindle library and pick up where you left off. One tap at the top brings back the reading controls. **Go home** returns to your own shelves.

**Requires a jailbroken Paperwhite 4, working scriptlets and KOReader.** You launch Leaf directly. Keep the `koreader/` folder on the device.

**[Download Leaf 0.4.0 · Full install ZIP](https://raw.githubusercontent.com/webdude223/Kindle_Launcher_LeafOS/main/downloads/Leaf-0.4.0-Full.zip)** · [Installation guide](READ%20FIRST.txt) · [SHA-256](downloads/SHA256SUMS)

[Experimental KPM install](kpm/README.md) · [Leaf app license](LICENSE)

This experimental build passed simulated display and input tests. Testing 0.4.0 on a physical Kindle is still pending.

![Leaf Home, library, reading stats, next volume, sleep settings and a fern illustration. Simulated Paperwhite 4 screens with sample books.](docs/Leaf-0.4.0-preview.png)

## What you need

- A jailbroken Paperwhite 4 with working Kindle scriptlets and KOReader installed in `koreader/` at the top of the drive.
- A backup of your books and any existing `leaf/` folder.

Leaf uses KOReader’s rendering and device libraries directly. The normal Kindle software remains in place. The launcher temporarily pauses the Kindle window manager and USB service, then attempts to restore them when you exit. This build does not support devices with a Kindle PIN. If you use a PIN, keep it enabled and skip this build.

## Install or update

1. Unzip the full download on your computer. Exit to Kindle Home before connecting USB.
2. Copy `leaf/` to the top of the drive beside `koreader/`. For upgrades, copy the **contents** into the existing folder. Keep `leaf/state/` and `leaf/art/` intact.
3. Copy just [Leaf.sh](documents/Leaf.sh) into the Kindle’s existing `documents/` folder.
4. Add DRM-free books to `documents/Leaf/`. Create that folder if needed. Leave `Leaf.sh.sdr` alone.
5. Eject, unplug and launch **Leaf**. Check **Settings → About Leaf** for version 0.4.0.

To reconnect over USB, open the top drawer, choose **Return to Kindle** and wait for Kindle Home. See the [installation and recovery guide](READ%20FIRST.txt) for details.

## Inside Leaf

- **Home** shows your current chapter, progress, and estimated time left. The little leaf travels with you.
- **Library** groups books by series, author, title, or genre and remembers which groups you collapsed. Turn past the last page to see the next available volume in order.
- **Reader** includes type controls, contents, bookmarks, notes, search and a tap-zone guide.
- **Reading stats** shows local estimates of reading time, pace and completed books across four time periods.
- **Sleep screen** supports book covers, three botanical prints, personal pictures, a sleep-time clock and the Leaf logo.

## Return to Kindle

Tap the top of a page, then tap the chevron and choose **Return to Kindle**. To remove Leaf, exit first. Back up the entire `leaf/` folder to keep your reading data. Move `documents/Leaf.sh` and the top-level `leaf/` folder off the drive. Your books in `documents/Leaf/` and the separate `koreader/` folder can stay in place.

## Credits

Created by [Benji](https://benjidoesai.com). Leaf is an independent project. [Source license](leaf/COPYING) · [KOReader attribution](leaf/NOTICE.txt) · [DM Sans](leaf/fonts/DM-OFL.txt) · [Lora](leaf/fonts/Lora-OFL.txt)
