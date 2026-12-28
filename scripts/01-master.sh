#!/usr/bin/env bash
# Master machine: K3s server, Docker and Node Exporter.
# Asks for a join token of your choice. Give the same one to 02-worker.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
read -rsp 'Join token: ' K3S_TOKEN; echo
export K3S_TOKEN
curl -fsSL https://get.k3s.io | sh -s - server --disable traefik
curl -fsSL https://get.docker.com | sudo sh
sudo usermod -aG docker "$USER"
mkdir -p ~/.kube
sudo install -m 600 -o "$USER" -g "$(id -gn)" /etc/rancher/k3s/k3s.yaml ~/.kube/config
echo 'export KUBECONFIG=$HOME/.kube/config' >> ~/.bashrc
bash scripts/node-exporter.sh
echo "Private IP for the worker: $(hostname -I | awk '{print $1}')"
