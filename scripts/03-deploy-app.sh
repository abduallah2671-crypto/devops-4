#!/usr/bin/env bash
# Builds and pushes the first image, then creates everything in k8s/.
set -euo pipefail
cd "$(dirname "$0")/.."
source config.env
export KUBECONFIG=$HOME/.kube/config
: "${DOCKERHUB_USER:?Set it in config.env}"

sudo cat /opt/a4-secrets/dockerhub_token | sudo docker login -u "$DOCKERHUB_USER" --password-stdin
sudo docker build -t "$DOCKERHUB_USER/taskdesk:latest" .
sudo docker push "$DOCKERHUB_USER/taskdesk:latest"

kubectl get secret db-secret >/dev/null 2>&1 ||
  kubectl create secret generic db-secret --from-literal=password="$(openssl rand -hex 16)"
kubectl apply -f k8s/db-pvc.yaml -f k8s/db-deployment.yaml -f k8s/db-service.yaml
kubectl rollout status deployment/db --timeout=180s
kubectl apply -f k8s/web-deployment.yaml -f k8s/web-service.yaml -f k8s/web-hpa.yaml
kubectl rollout status deployment/web --timeout=180s
kubectl get nodes,pods,svc,pvc,hpa -o wide
