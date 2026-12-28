#!/usr/bin/env bash
# Installs Node Exporter as a service on port 9100. Run on both machines.
set -euo pipefail
VERSION=1.9.1
cd "$(mktemp -d)"
curl -fsSL "https://github.com/prometheus/node_exporter/releases/download/v$VERSION/node_exporter-$VERSION.linux-amd64.tar.gz" | tar xz
sudo install "node_exporter-$VERSION.linux-amd64/node_exporter" /usr/local/bin/node_exporter
id node_exporter >/dev/null 2>&1 || sudo useradd --system --no-create-home --shell /usr/sbin/nologin node_exporter
sudo tee /etc/systemd/system/node_exporter.service >/dev/null <<'EOF'
[Unit]
Description=Prometheus Node Exporter
After=network-online.target

[Service]
User=node_exporter
ExecStart=/usr/local/bin/node_exporter
Restart=always

[Install]
WantedBy=multi-user.target
EOF
sudo systemctl daemon-reload
sudo systemctl enable --now node_exporter
sleep 2
curl -fsS localhost:9100/metrics | grep -m1 node_cpu_seconds_total
