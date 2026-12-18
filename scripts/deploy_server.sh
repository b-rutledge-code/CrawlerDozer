#!/bin/bash

# Deploy CrawlerDozer to PZ Server (nosteam mode)
# Prerequisites: Server must be running and in nosteam mode
# Paths derived from script location.

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MOD_ROOT="$(dirname "$SCRIPT_DIR")"
INFRA_DIR="$(cd "$MOD_ROOT/../../pz-server/pz-server-infra" && pwd)"

MOD_SOURCE="$MOD_ROOT/Contents/mods/CrawlerDozer"
MOD_NAME="CrawlerDozer"
SSH_KEY="${SSH_KEY:-$HOME/.ssh/pz-server-key.pem}"

echo -e "${GREEN}=== CrawlerDozer Server Deployment ===${NC}"

# Get the server IP
echo -e "${YELLOW}Getting server IP...${NC}"
cd "$INFRA_DIR"
SERVER_IP=$(./scripts/get-ip.sh)

if [ -z "$SERVER_IP" ]; then
    echo -e "${RED}Failed to get server IP!${NC}"
    exit 1
fi

echo -e "${GREEN}Server IP: ${SERVER_IP}${NC}"

echo -e "${YELLOW}Removing old mod from server...${NC}"
ssh -i "$SSH_KEY" ubuntu@$SERVER_IP "sudo rm -rf /opt/projectzomboid/data/mods/$MOD_NAME /tmp/$MOD_NAME"

echo -e "${YELLOW}Copying mod to server...${NC}"

# Ensure remote /tmp/MOD_NAME exists so rsync and later mv both see the same path
ssh -i "$SSH_KEY" ubuntu@$SERVER_IP "mkdir -p /tmp/$MOD_NAME"

# Sync only what the server needs (exclude same cruft as deploy_workshop: .DS_Store)
rsync -avz --delete \
  -e "ssh -i $SSH_KEY" \
  --exclude='.DS_Store' \
  "$MOD_SOURCE/" \
  "ubuntu@$SERVER_IP:/tmp/$MOD_NAME/"

# Move to mods directory with proper permissions
echo -e "${YELLOW}Installing mod on server...${NC}"
ssh -i "$SSH_KEY" ubuntu@$SERVER_IP "sudo mkdir -p /opt/projectzomboid/data/mods && sudo mv /tmp/$MOD_NAME /opt/projectzomboid/data/mods/ && sudo chown -R 1000:1000 /opt/projectzomboid/data/mods/$MOD_NAME"

echo -e "${GREEN}✓ Mod deployed to server!${NC}"
echo ""
echo -e "${YELLOW}Restarting server in nosteam mode...${NC}"
cd "$INFRA_DIR" && ./scripts/restart-server.sh

echo -e "${GREEN}✓ Server restarted!${NC}"
echo ""
echo -e "${GREEN}Done!${NC}"
