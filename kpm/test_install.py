"""Run installation hooks against an isolated simulated Kindle drive."""
from pathlib import Path
from tempfile import TemporaryDirectory
import hashlib
import json
import subprocess
import tarfile

HERE = Path(__file__).resolve().parent


def check():
    entry = json.loads((HERE / "manifest.json").read_bytes())["packages"]["leafos"]
    artifact, = entry["artifacts"]
    package = HERE / artifact["url"]
    assert hashlib.sha256(package.read_bytes()).hexdigest() == (HERE / "SHA256SUMS").read_text().split()[0]
    with TemporaryDirectory() as folder, tarfile.open(package, "r:gz") as archive:
        tmp = Path(folder)
        us = tmp / "us"
        app = us / "kmc/kpm/packages/leafos"
        app.mkdir(parents=True)
        assert all(f.isfile() or f.isdir() for f in archive)
        archive.extractall(app, filter="data")
        meta = json.loads((app / "manifest.json").read_bytes())
        assert meta["id"] == "leafos" and meta["manifest_version"] == 2
        assert all(meta[key] == value for key, value in artifact.items() if key != "url")
        assert all(meta[key] == value for key, value in entry.items() if key != "artifacts")
        for path in app.rglob("*.sh"):
            subprocess.run(["sh", "-n", path], check=True)
        pin = tmp / "userpasswdenabled"
        lock = tmp / "leaf-session"
        shortcut = us / "documents/Leaf.sh"

        def run(hook, *args, ok=True):
            script = (app / (hook + ".sh")).read_text()
            script = script.replace("/mnt/us", str(us)).replace("/tmp/leaf-session", str(lock))
            script = script.replace("/var/local/system/userpasswdenabled", str(pin))
            result = subprocess.run(["sh", "-c", script, hook, *args], cwd=app,
                                    capture_output=True, text=True)
            assert (result.returncode == 0) == ok, (hook, args, result.stderr)

        data = ["leaf/state/preferences.lua", "leaf/art/my.jpg", "documents/Leaf/my.epub",
                "koreader/settings.reader.lua", "documents/Leaf.sh.sdr/info"]
        for item in data:
            path = us / item
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(item)
        run("install", ok=False)
        assert not shortcut.exists()
        (us / "koreader/frontend").mkdir()
        (us / "koreader/luajit").touch(mode=0o755)
        (us / "koreader/setupkoenv.lua").touch()
        pin.touch()
        run("install", ok=False)
        pin.unlink()
        manual = us / "leaf/reader.lua"
        manual.write_text("manual")
        run("install", ok=False)
        assert manual.read_text() == "manual"
        manual.unlink()
        shortcut.write_text("existing shortcut")
        run("install", ok=False)
        run("uninstall")  # KPM rollback on hook failure
        assert shortcut.read_text() == "existing shortcut"
        shortcut.unlink()
        run("install")
        assert shortcut.read_bytes() == (app / "scriptlets/Leaf.sh").read_bytes()
        lock.mkdir()
        run("uninstall", ok=False)
        assert shortcut.exists()
        lock.rmdir()
        run("uninstall", "upgrade")
        run("install", "upgrade")
        assert shortcut.exists()
        run("uninstall")
        assert not shortcut.exists()
        assert (us / "documents/Leaf/my.epub").read_text() == "documents/Leaf/my.epub"
        (us / "documents/Leaf/my.epub").unlink()
        (us / "documents/Leaf").rmdir()
        run("install")
        assert (us / "documents/Leaf").is_dir()
        shortcut.write_text("edited by user")
        run("uninstall")
        assert shortcut.read_text() == "edited by user"
        for item in data:
            if not item.endswith(".epub"):
                assert (us / item).read_text() == item
    print("PASS — compatibility, conflict, rollback, upgrade, uninstall, data retention")


if __name__ == "__main__":
    check()
