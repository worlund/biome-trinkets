"""Uploads the release zip to CurseForge, for WoW Forever. Run by hand: Actions, Release, Run workflow.

    python tools/upload_curseforge.py            upload dist/BiomeTrinkets-<.toc version>.zip
    python tools/upload_curseforge.py --check    sign in and find the game version; upload nothing
    python tools/upload_curseforge.py --dry-run  print what would be sent; no network, no token

The token is the CF_API_KEY environment variable. The project is the .toc's X-Curse-Project-ID, the game version
its Interface (16001 -> 1.60.1). The changelog: the feat and fix subjects since the CF_SINCE environment variable
(the version CurseForge has now, such as 2.3.1); not set: since the release before.
"""
import json
import os
import re
import subprocess
import sys
import urllib.error
import urllib.request
import uuid
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TOC = ROOT / "addon" / "BiomeTrinkets" / "BiomeTrinkets.toc"
DIST = ROOT / "dist"
SITE = "https://wow.curseforge.com"
FOREVER = 88568  # CurseForge's game version type for WoW Forever
NOTES = "https://github.com/worlund/biome-trinkets/releases/tag/"
KINDS = {"feat": "New", "fix": "Fixed"}


def toc_field(name: str) -> str | None:
    found = re.search(rf"(?m)^## {re.escape(name)}:[ \t]*(\S+)", TOC.read_text("utf-8"))
    return found.group(1) if found else None


def game_version(interface: str) -> str:
    number = int(interface)
    return f"{number // 10000}.{number // 100 % 100}.{number % 100}"


def git(*args: str) -> str:
    return subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True, check=True).stdout


def changelog(version: str, since: str) -> str:
    tag = f"v{version}"
    lines = []
    try:
        before = f"v{since}" if since else git("describe", "--tags", "--abbrev=0", f"{tag}^").strip()
        for subject in git("log", "--no-merges", "--format=%s", f"{before}..{tag}").splitlines():
            found = re.match(r"(feat|fix)(\([^)]*\))?!?: (.+)", subject)
            if found:
                lines.append(f"- {KINDS[found.group(1)]}: {found.group(3)}")
    except (subprocess.CalledProcessError, FileNotFoundError):
        pass  # no tags here: the link alone
    lines.append(f"\nAll notes: {NOTES}{tag}")
    return "\n".join(lines).strip()


def call(path: str, token: str, body: bytes | None = None, content_type: str | None = None):
    request = urllib.request.Request(SITE + path, data=body, method="POST" if body else "GET")
    request.add_header("X-Api-Token", token)
    request.add_header("User-Agent", "release-upload")
    if content_type:
        request.add_header("Content-Type", content_type)
    with urllib.request.urlopen(request, timeout=120) as response:
        return json.loads(response.read().decode("utf-8") or "null")


def version_id(token: str, name: str) -> int:
    versions = call("/api/game/versions", token)
    for entry in versions:
        if entry.get("gameVersionTypeID") == FOREVER and entry.get("name") == name:
            return entry["id"]
    known = sorted(entry["name"] for entry in versions if entry.get("gameVersionTypeID") == FOREVER)
    raise LookupError(f"CurseForge has no Forever game version {name}; it has: {', '.join(known) or 'none'}")


def multipart(metadata: dict, archive: Path) -> tuple[bytes, str]:
    boundary = uuid.uuid4().hex
    body = (f'--{boundary}\r\nContent-Disposition: form-data; name="metadata"\r\n'
            f"Content-Type: application/json\r\n\r\n").encode() + json.dumps(metadata).encode("utf-8") + b"\r\n"
    body += (f'--{boundary}\r\nContent-Disposition: form-data; name="file"; filename="{archive.name}"\r\n'
             f"Content-Type: application/zip\r\n\r\n").encode() + archive.read_bytes() + b"\r\n"
    body += f"--{boundary}--\r\n".encode()
    return body, f"multipart/form-data; boundary={boundary}"


def main() -> int:
    args = sys.argv[1:]
    if args not in ([], ["--check"], ["--dry-run"]):
        print(__doc__)
        return 2
    mode = args[0][2:] if args else "upload"
    project, interface, version = toc_field("X-Curse-Project-ID"), toc_field("Interface"), toc_field("Version")
    if not (project and interface and version):
        print(f"{TOC.name} needs ## Interface, ## Version and ## X-Curse-Project-ID")
        return 1
    name = game_version(interface)
    archive = DIST / f"BiomeTrinkets-{version}.zip"
    if mode != "check" and not archive.is_file():
        print(f"no {archive.name} in dist/: nothing to upload")
        return 1
    since = os.environ.get("CF_SINCE", "").strip().removeprefix("v")
    if since and not git("tag", "--list", f"v{since}").strip():
        print(f"CF_SINCE: no release v{since}")
        return 1
    metadata = {"displayName": archive.stem, "gameVersions": [], "releaseType": "release",
                "changelog": changelog(version, since), "changelogType": "markdown"}
    if mode == "dry-run":
        print(f"would upload {archive.name} ({archive.stat().st_size} bytes) to project {project}, Forever {name}:")
        print(json.dumps(metadata, indent=2))
        return 0
    token = os.environ.get("CF_API_KEY", "").strip()
    if not token:
        print("CF_API_KEY is not set")
        return 1
    try:
        metadata["gameVersions"] = [version_id(token, name)]
        if mode == "check":
            print(f"token accepted; Forever {name} is game version {metadata['gameVersions'][0]}; project {project}")
            return 0
        body, content_type = multipart(metadata, archive)
        result = call(f"/api/projects/{project}/upload-file", token, body, content_type)
        print(f"uploaded {archive.name} to project {project}, Forever {name}: file {(result or {}).get('id')}")
    except urllib.error.HTTPError as error:
        print(f"CurseForge answered {error.code}: {error.read().decode('utf-8', 'replace')[:500]}")
        return 1
    except (urllib.error.URLError, LookupError) as error:
        print(f"CurseForge: {error}")
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
