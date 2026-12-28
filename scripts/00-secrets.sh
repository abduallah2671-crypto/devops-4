#!/usr/bin/env bash
# Asks once for the two passwords and keeps them in files only root can read.
set -euo pipefail
sudo install -d -m 700 /opt/a4-secrets
ask() {
  read -rsp "$1: " VALUE; echo
  VALUE=${VALUE// /}
  # Some browser terminals paste twice. Two identical halves mean one value.
  HALF=$(( ${#VALUE} / 2 ))
  if [ "$HALF" -gt 0 ] && [ "${VALUE:0:HALF}" = "${VALUE:HALF}" ]; then VALUE=${VALUE:0:HALF}; fi
  echo "  received ${#VALUE} characters (expected $3)"
  printf %s "$VALUE" | sudo tee "/opt/a4-secrets/$2" >/dev/null
  sudo chmod 600 "/opt/a4-secrets/$2"
}
ask "Docker Hub access token" dockerhub_token 36
ask "Gmail App Password" gmail_app_password 16
echo "Saved"
