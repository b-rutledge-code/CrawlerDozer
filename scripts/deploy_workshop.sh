#!/bin/bash
# Stage CrawlerDozer for the in-game Workshop uploader.
# PZwiki: ~/Zomboid/Workshop/<name>/Contents/mods/<ModId>/... + workshop.txt + preview.png
# Note: dev/ hooks are intentionally excluded from Workshop builds.
#
# Usage:
#   ./scripts/deploy_workshop.sh

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

SRC="$PROJECT_ROOT/Contents/mods/CrawlerDozer"
TARGET_DIR="$HOME/Zomboid/Workshop"
WORKSHOP_MOD="$TARGET_DIR/CrawlerDozer"
CONTENTS_MOD="$WORKSHOP_MOD/Contents/mods/CrawlerDozer"

if [ ! -d "$SRC/42.20" ]; then
    echo "Mod source not found: $SRC/42.20"
    exit 1
fi

if [ ! -f "$PROJECT_ROOT/workshop.txt" ]; then
    echo "Missing workshop.txt at mod root"
    exit 1
fi

if [ -d "$WORKSHOP_MOD" ]; then
    echo "Removing existing Workshop mod directory..."
    rm -rf "$WORKSHOP_MOD"
fi

echo "Creating Workshop structure..."
mkdir -p "$CONTENTS_MOD"

if [ -d "$SRC/common" ]; then
    cp -r "$SRC/common" "$CONTENTS_MOD/"
else
    mkdir -p "$CONTENTS_MOD/common"
fi

echo "Copying 42.20..."
cp -r "$SRC/42.20" "$CONTENTS_MOD/"

cp "$PROJECT_ROOT/workshop.txt" "$WORKSHOP_MOD/"
# Prefer motion preview when present (Steam Workshop thumb); keep PNG as fallback / still.
if [ -f "$PROJECT_ROOT/preview.gif" ]; then
    cp "$PROJECT_ROOT/preview.gif" "$WORKSHOP_MOD/"
    echo "Staged preview.gif (motion thumb)"
fi
if [ -f "$PROJECT_ROOT/preview.png" ]; then
    cp "$PROJECT_ROOT/preview.png" "$WORKSHOP_MOD/"
elif [ ! -f "$PROJECT_ROOT/preview.gif" ]; then
    echo "No preview.gif / preview.png at mod root — add one for the Workshop thumb"
fi

echo "Cleaning up..."
find "$WORKSHOP_MOD" -name ".DS_Store" -delete

echo "Deployed to $WORKSHOP_MOD"
echo "  Structure: Contents/mods/CrawlerDozer/{common,42.20}"
echo "  Next: Run game → Workshop → Create and update items"
