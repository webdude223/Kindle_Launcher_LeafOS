# Leaf OS for Kindle Paperwhite 4

- Package name — Leaf OS (leafos)
- Package author — [Benji](https://github.com/webdude223)
- Source code — https://github.com/webdude223/Kindle_Launcher_LeafOS
- Application license — GNU AGPL v3, see LICENSE and leaf/NOTICE.txt
- Fonts — DM Sans and Lora, see the SIL OFL notices in leaf/fonts
- KPM integration hooks and scriptlet — GPL v3, see COPYING-KPM

This experimental build uses the runtime from an existing installation of
KOReader at /mnt/us/koreader. It does not install or update that runtime.
Keep your PIN enabled if you use one and skip this build. Working Kindle
scriptlets are required. Only the Paperwhite 4 is targeted. Physical testing
of this package is pending.

Exit Leaf before installation, updates or removal. Back up leaf/ and
documents/Leaf/ first. Use either USB installation or KPM. The installer
stops if it detects an existing manual installation or a different shortcut.

Open Leaf from the Kindle library. Add DRM-free books to documents/Leaf/.
Tap the top of the page, then the chevron, then Return to Kindle before
connecting USB. Leaf temporarily pauses the Kindle window manager and USB
service and attempts to restore them on exit. No firmware changes are made.

KPM manages the app files. Uninstall removes the matching shortcut and
leaves leaf/state/, leaf/art/, leaf/session.log and documents/Leaf/ alone.
