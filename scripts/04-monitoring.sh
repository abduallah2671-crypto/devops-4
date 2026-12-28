#!/usr/bin/env bash
# Prometheus, Alertmanager, Blackbox exporter and Grafana as Docker containers.
# Safe to run again after changing config.env (for example ALERT_TO).
set -euo pipefail
cd "$(dirname "$0")/.."
source config.env
export KUBECONFIG=$HOME/.kube/config
node_ip() { kubectl get nodes -l "$1" -o jsonpath='{.items[0].status.addresses[?(@.type=="InternalIP")].address}'; }
MASTER_PRIVATE_IP=$(node_ip node-role.kubernetes.io/control-plane)
WORKER_PRIVATE_IP=$(node_ip '!node-role.kubernetes.io/control-plane')
for v in MASTER_PUBLIC_IP MASTER_PRIVATE_IP WORKER_PRIVATE_IP REG_NO ALERT_FROM ALERT_TO; do
  [ -n "${!v:-}" ] || { echo "Set $v in config.env"; exit 1; }
done
CONF=/opt/monitoring
sudo mkdir -p $CONF/grafana/dashboards
render() {
  sed -e "s|MASTER_PRIVATE_IP|$MASTER_PRIVATE_IP|g" -e "s|WORKER_PRIVATE_IP|$WORKER_PRIVATE_IP|g" \
      -e "s|ALERT_FROM|$ALERT_FROM|g" -e "s|ALERT_TO|$ALERT_TO|g" -e "s|REG_NO|$REG_NO|g" "$1" |
    sudo tee "$2" >/dev/null
}
render monitoring/prometheus.yml $CONF/prometheus.yml
render monitoring/alerts.yml $CONF/alerts.yml
render monitoring/alertmanager.yml $CONF/alertmanager.yml
render monitoring/grafana/datasource.yml $CONF/grafana/datasource.yml
render monitoring/grafana/dashboards.yml $CONF/grafana/dashboards.yml
render monitoring/grafana/cluster-monitoring.json $CONF/grafana/dashboards/cluster-monitoring.json

sudo cp /opt/a4-secrets/gmail_app_password $CONF/gmail_app_password
# 65534 is the user Alertmanager runs as inside its container.
sudo chown 65534 $CONF/gmail_app_password && sudo chmod 400 $CONF/gmail_app_password
if ! sudo test -s $CONF/grafana_admin_password; then
  openssl rand -hex 12 | tr -d '\n' | sudo tee $CONF/grafana_admin_password >/dev/null
  openssl rand -hex 8 | tr -d '\n' | sudo tee $CONF/grafana_viewer_password >/dev/null
  sudo chmod 600 $CONF/grafana_*_password
fi
GF_ADMIN=$(sudo cat $CONF/grafana_admin_password)
GF_VIEWER=$(sudo cat $CONF/grafana_viewer_password)

sudo docker network inspect monitoring >/dev/null 2>&1 || sudo docker network create monitoring
sudo docker rm -f prometheus alertmanager blackbox grafana >/dev/null 2>&1 || true

sudo docker run -d --name blackbox --network monitoring --restart unless-stopped \
  prom/blackbox-exporter:v0.27.0

sudo docker run -d --name alertmanager --network monitoring --restart unless-stopped \
  -p 127.0.0.1:9093:9093 \
  -v $CONF/alertmanager.yml:/etc/alertmanager/alertmanager.yml:ro \
  -v $CONF/gmail_app_password:/etc/alertmanager/gmail_app_password:ro \
  prom/alertmanager:v0.28.1

sudo docker run -d --name prometheus --network monitoring --restart unless-stopped \
  -p 9090:9090 \
  -v $CONF/prometheus.yml:/etc/prometheus/prometheus.yml:ro \
  -v $CONF/alerts.yml:/etc/prometheus/alerts.yml:ro \
  -v prometheus-data:/prometheus \
  prom/prometheus:v3.5.0 \
  --config.file=/etc/prometheus/prometheus.yml \
  --storage.tsdb.path=/prometheus \
  --web.external-url="http://$MASTER_PUBLIC_IP:9090"

sudo docker run -d --name grafana --network monitoring --restart unless-stopped \
  -p 3000:3000 \
  -e GF_SECURITY_ADMIN_PASSWORD="$GF_ADMIN" \
  -e GF_USERS_ALLOW_SIGN_UP=false \
  -v grafana-data:/var/lib/grafana \
  -v $CONF/grafana/datasource.yml:/etc/grafana/provisioning/datasources/datasource.yml:ro \
  -v $CONF/grafana/dashboards.yml:/etc/grafana/provisioning/dashboards/dashboards.yml:ro \
  -v $CONF/grafana/dashboards:/etc/grafana/dashboards:ro \
  grafana/grafana:12.1.0

echo "Waiting for Grafana"
for _ in $(seq 60); do curl -fs localhost:3000/api/health >/dev/null && break; sleep 2; done
# New users get the Viewer role by default. A second run answers "already exists".
curl -s -u "admin:$GF_ADMIN" -H 'Content-Type: application/json' localhost:3000/api/admin/users \
  -d "{\"name\":\"Evaluator\",\"login\":\"evaluator\",\"password\":\"$GF_VIEWER\"}"
echo
echo "Viewer login for the Google form: evaluator"
echo "Its password: sudo cat $CONF/grafana_viewer_password"
sleep 20
curl -s localhost:9090/api/v1/targets | python3 -c '
import json, sys
for t in json.load(sys.stdin)["data"]["activeTargets"]:
    print(t["health"], t["labels"]["job"], t["labels"]["instance"], t["lastError"])'
