#!/usr/bin/env bash
# Worker machine: K3s agent and Node Exporter.
# Usage: bash scripts/02-worker.sh <master-private-ip>
set -euo pipefail
cd "$(dirname "$0")/.."
read -rsp 'Join token: ' K3S_TOKEN; echo
export K3S_TOKEN K3S_URL="https://$1:6443"
curl -fsSL https://get.k3s.io | sh -s - agent
bash scripts/node-exporter.sh
