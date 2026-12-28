#!/usr/bin/env bash
# Asks once for the two passwords and keeps them in files only root can read.
set -euo pipefail
sudo install -d -m 700 /opt/a4-secrets
ask() {
  read -rsp "$1: " VALUE; echo
  printf %s "${VALUE// /}" | sudo tee "/opt/a4-secrets/$2" >/dev/null
  sudo chmod 600 "/opt/a4-secrets/$2"
}
ask "Docker Hub access token" dockerhub_token
ask "Gmail App Password" gmail_app_password
echo "Saved"
