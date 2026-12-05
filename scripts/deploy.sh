#!/bin/bash

# Deploy CrawlerDozer to ~/Zomboid/mods (local testing)
# Prerequisites: none. Run from project root or scripts/

set -e

GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m'

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(dirname "$SCRIPT_DIR")"

TARGET_DIR="$HOME/Zomboid/mods/CrawlerDozer"
SRC="$PROJECT_ROOT/Contents/mods/CrawlerDozer"

echo -e "${GREEN}=== CrawlerDozer Local Deployment ===${NC}"

if [ -d "$TARGET_DIR" ]; then
    echo -e "${YELLOW}Removing existing mod directory...${NC}"
    rm -rf "$TARGET_DIR"
fi

echo -e "${YELLOW}Copying mod to Zomboid/mods...${NC}"
cp -rf "$SRC" "$(dirname "$TARGET_DIR")/"

# Overlay local MCP probe hooks (EnterDebug, etc.) — not part of Contents/Workshop.
DEV_LUA="$PROJECT_ROOT/dev/media/lua"
if [ -d "$DEV_LUA" ]; then
    echo -e "${YELLOW}Overlaying dev MCP hooks...${NC}"
    cp -R "$DEV_LUA/." "$TARGET_DIR/42.20/media/lua/"
fi

echo -e "${GREEN}✓ Mod copied to $TARGET_DIR${NC}"
echo ""
echo -e "${GREEN}Done!${NC}"
