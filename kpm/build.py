"""Rebuild the KPM v2 distribution from the checksum-pinned public USB ZIP."""
from pathlib import Path
import gzip
import hashlib
import io
import json
import tarfile
import zipfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
META = HERE / "package"


def change(files, name, before, after, count=1):
    data = files[name].decode()
    if data.count(before) != count:
        raise ValueError(f"Unexpected source in {name}, check KPM paths")
    files[name] = data.replace(before, after).encode()


def adapt_paths(files):
    # KPM owns its application directory. Never store user data there.
    shell = "leaf/launch.sh"
    change(files, shell, "app=/mnt/us/leaf", 'app="$LEAF_APP_DIR"')
    change(files, shell, "./luajit /mnt/us/leaf/reader.lua", './luajit "$app/reader.lua"')
    change(files, shell, '"$app/session.log"', '"/mnt/us/leaf/session.log"')
    lua = "leaf/reader.lua"
    change(files, lua, 'local base="/mnt/us/leaf"', 'local base=assert(os.getenv("LEAF_APP_DIR"))')
    change(files, lua, 'base.."/state', '"/mnt/us/leaf/state', 3)
    change(files, "leaf/sleep.lua", 'self.path.."/art"', '"/mnt/us/leaf/art"')
    change(files, "leaf/sleep.lua",
           'self.path..(mode=="personal" and "/art/" or "/botanical/")',
           '(mode=="personal" and "/mnt/us/leaf/art/" or self.path.."/botanical/")')


def build():
    meta = json.loads((META / "manifest.json").read_bytes())
    version = ".".join(map(str, meta["version"]))
    source = ROOT / "downloads" / f"Leaf-{version}-Full.zip"
    digest = hashlib.sha256(source.read_bytes()).hexdigest()
    if f"{digest}  {source.name}" not in (source.parent / "SHA256SUMS").read_text().splitlines():
        raise ValueError("Full ZIP checksum mismatch")
    with zipfile.ZipFile(source) as archive:
        files = {p: archive.read(p) for p in archive.namelist()
                 if p.startswith("leaf/") and not p.endswith("/")}
    if any(".." in Path(p).parts or p.startswith(("leaf/state/", "leaf/art/"))
           or p.endswith(("session.log", ".epub", ".pdf")) for p in files):
        raise ValueError("Unexpected paths in release")
    adapt_paths(files)
    files["LICENSE"] = (ROOT / "LICENSE").read_bytes()
    for name in ("README.md", "COPYING-KPM", "install.sh", "uninstall.sh", "launch.sh",
                 "manifest.json", "scriptlets/Leaf.sh"):
        files[name] = (META / name).read_bytes()

    url = f"packages/leafos/artifacts/leafos_{version}_kindlehf.kpkg"
    package = HERE / url
    package.parent.mkdir(parents=True, exist_ok=True)
    with package.open("wb") as fp, gzip.GzipFile(fileobj=fp, filename="", mode="wb", mtime=0) as gz:
        with tarfile.open(fileobj=gz, mode="w", format=tarfile.USTAR_FORMAT) as tar:
            dirs = {str(d) for p in files for d in Path(p).parents if str(d) != "."}
            for name in sorted(dirs):
                info = tarfile.TarInfo(name)
                info.type, info.mode = tarfile.DIRTYPE, 0o755
                tar.addfile(info)
            for name, data in sorted(files.items()):
                info = tarfile.TarInfo(name)
                info.mode = 0o755 if name.endswith(".sh") else 0o644
                info.size = len(data)
                tar.addfile(info, io.BytesIO(data))
    artifact = {"url": url, **{k: meta[k] for k in ("version", "dependencies", "supported_platforms")}}
    entry = {k: meta[k] for k in ("name", "author", "description")}
    entry["artifacts"] = [artifact]
    repo = {"manifest_version": 2, "id": "leaf-reader", "name": "Leaf OS by Benji",
            "description": "Experimental Leaf OS releases for the Kindle Paperwhite 4.",
            "packages": {meta["id"]: entry}}
    (HERE / "manifest.json").write_text(json.dumps(repo, indent=2) + "\n")
    sha = hashlib.sha256(package.read_bytes()).hexdigest()
    (HERE / "SHA256SUMS").write_text(f"{sha}  {url}\n")
    print(package.name, len(files), "files", sha)


if __name__ == "__main__":
    build()
