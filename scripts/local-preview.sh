#!/usr/bin/env bash
# Runs the app from an image built on the master, before Docker Hub is set up.
# scripts/03-deploy-app.sh later replaces it with the Docker Hub image.
set -euo pipefail
cd "$(dirname "$0")/.."
export KUBECONFIG=$HOME/.kube/config
sudo docker build -q -t docker.io/abdullah2671/taskdesk:local .
sudo docker save docker.io/abdullah2671/taskdesk:local | sudo k3s ctr images import -
kubectl get secret db-secret >/dev/null 2>&1 ||
  kubectl create secret generic db-secret --from-literal=password="$(openssl rand -hex 16)"
kubectl apply -f k8s/db-pvc.yaml -f k8s/db-deployment.yaml -f k8s/db-service.yaml
kubectl rollout status deployment/db --timeout=180s
# Only the master has the local image, so the pods stay there for now.
sed -e 's|taskdesk:latest|taskdesk:local|' \
    -e "s|^      containers:|      nodeSelector: {kubernetes.io/hostname: $(hostname)}\n      containers:|" \
    k8s/web-deployment.yaml | kubectl apply -f -
kubectl apply -f k8s/web-service.yaml -f k8s/web-hpa.yaml
kubectl rollout status deployment/web --timeout=180s
# Without the Gmail App Password the alerts still fire, but no email is sent.
sudo test -e /opt/a4-secrets/gmail_app_password || sudo touch /opt/a4-secrets/gmail_app_password
bash scripts/04-monitoring.sh
kubectl get nodes,pods,svc,pvc,hpa -o wide
