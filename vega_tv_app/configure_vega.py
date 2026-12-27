#!/usr/bin/env python3
"""
Configure generated Amazon Vega OS project with Zıdlas IPTV App.tsx, icon,
and W3C Media manifest.toml service declarations.
"""
import re
import shutil
import sys
from pathlib import Path

W3C_SERVICES = [
    "com.amazon.mediametrics.service",
    "com.amazon.media.server",
    "com.amazon.gipc.uuid.*",
    "com.amazon.media.playersession.service",
    "com.amazon.audio.stream",
]


def main() -> None:
    if len(sys.argv) < 3:
        print("Usage: configure_vega.py <vega_project_dir> <version>")
        sys.exit(1)

    proj = Path(sys.argv[1]).resolve()
    version = sys.argv[2].strip()
    repo_root = Path(__file__).resolve().parent.parent

    # Copy App.tsx into src/App.tsx (or root App.tsx if src/ doesn't exist)
    src_app = repo_root / "vega_tv_app" / "App.tsx"
    dst_app = proj / "src" / "App.tsx" if (proj / "src").exists() else proj / "App.tsx"
    shutil.copy2(src_app, dst_app)
    print(f"Copied App.tsx -> {dst_app}")

    # Copy app icon if available
    icon_src = repo_root / "assets" / "app_icon.png"
    if icon_src.exists():
        img_dir = proj / "assets" / "image"
        img_dir.mkdir(parents=True, exist_ok=True)
        shutil.copy2(icon_src, img_dir / "app-icon.png")

    # Patch manifest.toml
    manifest = proj / "manifest.toml"
    if not manifest.exists():
        print("WARNING: manifest.toml not found in generated project")
        return

    txt = manifest.read_text(encoding="utf-8")
    txt = re.sub(r'(?m)^title\s*=\s*"[^"]*"', 'title = "Zıdlas IPTV"', txt)
    txt = re.sub(r'(?m)^version\s*=\s*"[^"]*"', f'version = "{version}"', txt)

    # Ensure W3C Media [wants.service] entries exist
    missing = [s for s in W3C_SERVICES if s not in txt]
    if missing:
        if "[wants]" not in txt:
            txt += "\n[wants]\n"
        for svc in missing:
            txt += f'\n[[wants.service]]\nid = "{svc}"\n'

    manifest.write_text(txt, encoding="utf-8")
    print("Patched manifest.toml successfully.")


if __name__ == "__main__":
    main()
