#!/usr/bin/env bash
# Jenkins on the master machine with the pipeline job already created.
set -euo pipefail
cd "$(dirname "$0")/.."
source config.env
: "${DOCKERHUB_USER:?Set it in config.env}" "${GITHUB_REPO:?Set it in config.env}" "${MASTER_PUBLIC_IP:?Set it in config.env}"

sudo apt-get update
sudo apt-get install -y fontconfig openjdk-21-jre wget git
sudo mkdir -p /etc/apt/keyrings
sudo wget -qO /etc/apt/keyrings/jenkins-keyring.asc https://pkg.jenkins.io/debian-stable/jenkins.io-2026.key
echo "deb [signed-by=/etc/apt/keyrings/jenkins-keyring.asc] https://pkg.jenkins.io/debian-stable binary/" |
  sudo tee /etc/apt/sources.list.d/jenkins.list >/dev/null
sudo apt-get update
sudo apt-get install -y jenkins
sudo systemctl stop jenkins

# Jenkins needs Docker to build and the K3s kubeconfig to deploy.
sudo usermod -aG docker jenkins
sudo install -d -o jenkins -g jenkins -m 700 /var/lib/jenkins/.kube /var/lib/jenkins/casc-secrets
sudo install -o jenkins -g jenkins -m 600 /etc/rancher/k3s/k3s.yaml /var/lib/jenkins/.kube/config

put_secret() { sudo tee "/var/lib/jenkins/casc-secrets/$1" >/dev/null; sudo chown jenkins: "/var/lib/jenkins/casc-secrets/$1"; sudo chmod 400 "/var/lib/jenkins/casc-secrets/$1"; }
sudo cat /opt/a4-secrets/dockerhub_token | put_secret DOCKERHUB_TOKEN
sudo test -s /var/lib/jenkins/casc-secrets/ADMIN_PASSWORD || openssl rand -hex 12 | tr -d '\n' | put_secret ADMIN_PASSWORD

PIM=2.13.2
wget -qO /tmp/jpm.jar "https://github.com/jenkinsci/plugin-installation-manager-tool/releases/download/$PIM/jenkins-plugin-manager-$PIM.jar"
sudo java -jar /tmp/jpm.jar --war /usr/share/java/jenkins.war -d /var/lib/jenkins/plugins \
  --plugins workflow-aggregator git github credentials-binding timestamper job-dsl configuration-as-code
sudo chown -R jenkins: /var/lib/jenkins/plugins

sudo tee /var/lib/jenkins/casc.yaml >/dev/null <<EOF
jenkins:
  numExecutors: 1
  securityRealm:
    local:
      allowsSignup: false
      users:
        - id: admin
          password: "\${ADMIN_PASSWORD}"
  authorizationStrategy:
    loggedInUsersCanDoAnything:
      allowAnonymousRead: false
credentials:
  system:
    domainCredentials:
      - credentials:
          - usernamePassword:
              scope: GLOBAL
              id: dockerhub
              username: "$DOCKERHUB_USER"
              password: "\${DOCKERHUB_TOKEN}"
unclassified:
  location:
    url: http://$MASTER_PUBLIC_IP:8080/
jobs:
  - script: |
      pipelineJob('devops-4') {
        properties { pipelineTriggers { triggers { githubPush() } } }
        definition {
          cpsScm {
            scm { git { remote { url('$GITHUB_REPO') } ; branch('*/main') } }
            scriptPath('Jenkinsfile')
          }
        }
      }
EOF
sudo chown jenkins: /var/lib/jenkins/casc.yaml
sudo mkdir -p /etc/systemd/system/jenkins.service.d
sudo tee /etc/systemd/system/jenkins.service.d/override.conf >/dev/null <<'EOF'
[Service]
Environment="JAVA_OPTS=-Djava.awt.headless=true -Djenkins.install.runSetupWizard=false -Xmx1g"
Environment="CASC_JENKINS_CONFIG=/var/lib/jenkins/casc.yaml"
Environment="SECRETS=/var/lib/jenkins/casc-secrets"
EOF
sudo systemctl daemon-reload
sudo systemctl enable --now jenkins
echo "Jenkins: http://$MASTER_PUBLIC_IP:8080  user: admin"
echo "Password: sudo cat /var/lib/jenkins/casc-secrets/ADMIN_PASSWORD"
echo "Webhook for the GitHub repo: http://$MASTER_PUBLIC_IP:8080/github-webhook/"
