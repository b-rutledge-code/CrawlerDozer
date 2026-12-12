#!/bin/bash
# Upload staged CrawlerDozer to Steam Workshop via steamcmd (no in-game uploader).
#
# Expects a fresh stage at ~/Zomboid/Workshop/CrawlerDozer from deploy_workshop.sh.
# Builds a temp VDF from that stage's workshop.txt + preview.gif/png.
#
# Usage:
#   ./scripts/upload_workshop.sh --dry-run 1.0.2 $'Improved security screen winch animations\nDozer in dig mode now clears stumps and random vegetation'
#   ./scripts/upload_workshop.sh 1.0.2 $'Improved ...\nDozer ...'
#
# Requires: steamcmd, STEAM_USERNAME (one-time steamcmd login caches the session).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
WORKSHOP_MOD="${HOME}/Zomboid/Workshop/CrawlerDozer"
APPID="108600"

DRY_RUN=0
if [ "${1:-}" = "--dry-run" ]; then
    DRY_RUN=1
    shift
fi

if [ "$#" -lt 1 ]; then
    echo "Usage: $0 [--dry-run] <modversion> [changenote text...]"
    echo "  changenote may be extra args, or omit to read from stdin."
    exit 1
fi

MODVERSION="$1"
shift

if [ "$#" -gt 0 ]; then
    CHANGENOTE_BODY="$*"
elif [ ! -t 0 ]; then
    CHANGENOTE_BODY="$(cat)"
else
    echo "Error: pass changenote text as args, or pipe it on stdin."
    exit 1
fi

# Workshop release notes: version header + player changenote (same as in-game upload habit).
CHANGENOTE="${MODVERSION}

${CHANGENOTE_BODY}"

if [ ! -d "$WORKSHOP_MOD/Contents" ]; then
    echo "Error: staged Workshop folder missing Contents/: $WORKSHOP_MOD"
    echo "Run ./scripts/deploy_workshop.sh first."
    exit 1
fi

if [ ! -f "$WORKSHOP_MOD/workshop.txt" ]; then
    echo "Error: missing staged workshop.txt at $WORKSHOP_MOD"
    exit 1
fi

if [ -f "$WORKSHOP_MOD/preview.gif" ]; then
    PREVIEW="$WORKSHOP_MOD/preview.gif"
elif [ -f "$WORKSHOP_MOD/preview.png" ]; then
    PREVIEW="$WORKSHOP_MOD/preview.png"
else
    echo "Error: no preview.gif / preview.png in $WORKSHOP_MOD"
    exit 1
fi

# contentfolder = Contents/ (matches PZ SteamWorkshopItem.getContentFolder → mods/<id>/ layout).
CONTENTFOLDER="$WORKSHOP_MOD/Contents"

MOD_ID_DIR="$(find "$CONTENTFOLDER/mods" -mindepth 1 -maxdepth 1 -type d | head -1 || true)"
if [ -z "$MOD_ID_DIR" ]; then
    echo "Error: no Contents/mods/<ModId>/ under $CONTENTFOLDER"
    exit 1
fi
MOD_ID="$(basename "$MOD_ID_DIR")"

if ! command -v steamcmd >/dev/null 2>&1; then
    echo "Error: steamcmd not found. Install with: brew install steamcmd"
    exit 1
fi

if [ -z "${STEAM_USERNAME:-}" ]; then
    echo "Error: set STEAM_USERNAME (Steam account that owns the Workshop item)."
    exit 1
fi

VDF_OUT="$(mktemp -t crawlerdozer_workshop_XXXXXX.vdf)"
cleanup() { rm -f "$VDF_OUT"; }
trap cleanup EXIT

# Build VDF from staged workshop.txt; append PZ footer (Workshop ID / Mod ID).
python3 - "$WORKSHOP_MOD/workshop.txt" "$CONTENTFOLDER" "$PREVIEW" "$CHANGENOTE" "$MOD_ID" "$VDF_OUT" <<'PY'
import sys
from pathlib import Path

workshop_txt, contentfolder, preview, changenote, mod_id, out_path = sys.argv[1:7]

title = ""
published_id = ""
visibility_key = "public"
desc_lines = []

for raw in Path(workshop_txt).read_text(encoding="utf-8").splitlines():
    line = raw.rstrip("\n")
    if line.startswith("title="):
        title = line[len("title=") :]
    elif line.startswith("id="):
        published_id = line[len("id=") :].strip()
    elif line.startswith("visibility="):
        visibility_key = line[len("visibility=") :].strip().lower()
    elif line.startswith("description="):
        desc_lines.append(line[len("description=") :])

if not published_id:
    raise SystemExit("workshop.txt missing id=")
if not title:
    raise SystemExit("workshop.txt missing title=")

description = "\n".join(desc_lines)
if description and not description.endswith("\n"):
    description += "\n"
description += f"\nWorkshop ID: {published_id}\nMod ID: {mod_id}"

vis_map = {"public": "0", "friendsOnly": "1", "friendsonly": "1", "private": "2", "unlisted": "2"}
visibility = vis_map.get(visibility_key, "0")


def vdf_escape(s: str) -> str:
    return s.replace("\\", "\\\\").replace('"', '\\"')


# Steam VDF strings use literal \n sequences for newlines in changenote/description.
def vdf_string(s: str) -> str:
    return vdf_escape(s).replace("\n", "\\n")


body = f'''"workshopitem"
{{
    "appid"           "108600"
    "publishedfileid" "{vdf_escape(published_id)}"
    "contentfolder"   "{vdf_escape(contentfolder)}"
    "previewfile"     "{vdf_escape(preview)}"
    "visibility"      "{visibility}"
    "title"           "{vdf_escape(title)}"
    "description"     "{vdf_string(description)}"
    "changenote"      "{vdf_string(changenote)}"
}}
'''
Path(out_path).write_text(body, encoding="utf-8")
print(f"publishedfileid={published_id}")
print(f"title={title}")
print(f"contentfolder={contentfolder}")
print(f"previewfile={preview}")
print(f"visibility={visibility_key}->{visibility}")
print(f"mod_id={mod_id}")
print("--- changenote ---")
print(changenote)
print("--- end changenote ---")
PY

echo ""
echo "VDF written: $VDF_OUT"
if [ "$DRY_RUN" -eq 1 ]; then
    echo "(dry-run) Skipping steamcmd. VDF contents:"
    cat "$VDF_OUT"
    echo ""
    echo "Would run: steamcmd +login \"\$STEAM_USERNAME\" +workshop_build_item \"$VDF_OUT\" +quit"
    exit 0
fi

echo "Uploading to Steam Workshop as $STEAM_USERNAME ..."
steamcmd +login "$STEAM_USERNAME" +workshop_build_item "$VDF_OUT" +quit

echo ""
echo "Upload submitted. Check https://steamcommunity.com/sharedfiles/filedetails/?id=$(grep '^id=' "$WORKSHOP_MOD/workshop.txt" | cut -d= -f2)"
