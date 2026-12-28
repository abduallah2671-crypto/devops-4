#!/usr/bin/env bash
# Asks for the two codes, checks their form and keeps them in files only root can read.
set -euo pipefail
sudo install -d -m 700 /opt/a4-secrets

read_stars() {
  VALUE=
  while true; do
    IFS= read -rsn1 CH || exit 1
    case "$CH" in
      '') break ;;
      $'\x7f') VALUE=${VALUE%?} ;;
      *) VALUE+=$CH; printf '*' ;;
    esac
  done
  echo
  VALUE=${VALUE//[^A-Za-z0-9_-]/}
  # Some browser terminals paste twice. Two identical halves mean one value.
  HALF=$(( ${#VALUE} / 2 ))
  if [ "$HALF" -gt 0 ] && [ "${VALUE:0:HALF}" = "${VALUE:HALF}" ]; then VALUE=${VALUE:0:HALF}; fi
}

ask() {
  while true; do
    printf '\n%s\nPaste it here, then press Enter: ' "$1"
    read_stars
    if [[ "$VALUE" =~ $3 ]]; then break; fi
    if [ -z "$VALUE" ] && [ "$4" = optional ]; then echo "Skipped"; return 0; fi
    echo "WRONG: got ${#VALUE} characters. $5 Copy it again and retry."
  done
  printf %s "$VALUE" | sudo tee "/opt/a4-secrets/$2" >/dev/null
  sudo chmod 600 "/opt/a4-secrets/$2"
  echo "CORRECT"
}

ask "1. DOCKER HUB TOKEN" dockerhub_token '^dckr_pat_[A-Za-z0-9_-]{20,}$' required "It must start with dckr_pat_."
ask "2. GMAIL APP PASSWORD (Enter alone skips it)" gmail_app_password '^[A-Za-z]{16}$' optional "It must be 16 letters."
printf '\nSAVED\n'
