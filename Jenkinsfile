pipeline {
    agent any
    options {
        disableConcurrentBuilds()
        timestamps()
        timeout(time: 8, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '20'))
    }
    triggers { githubPush() }
    environment {
        DOCKERHUB = credentials('dockerhub')
        KUBECONFIG = '/var/lib/jenkins/.kube/config'
    }
    stages {
        stage('Checkout') {
            steps {
                checkout scm
                script {
                    env.IMAGE = "${env.DOCKERHUB_USR}/taskdesk"
                    env.TAG = "${env.BUILD_NUMBER}-${env.GIT_COMMIT.take(7)}"
                }
                sh 'echo "RESPONSE_DELAY is $(cat RESPONSE_DELAY)"'
            }
        }
        stage('Build image') {
            steps { sh 'docker build -t "$IMAGE:$TAG" -t "$IMAGE:latest" .' }
        }
        stage('Push to Docker Hub') {
            steps {
                sh '''
                    echo "$DOCKERHUB_PSW" | docker login -u "$DOCKERHUB_USR" --password-stdin
                    docker push "$IMAGE:$TAG"
                    docker push "$IMAGE:latest"
                '''
            }
        }
        stage('Roll out on K3s') {
            steps {
                sh '''
                    kubectl set image deployment/web web="$IMAGE:$TAG"
                    kubectl rollout status deployment/web --timeout=180s
                '''
            }
        }
    }
    post {
        failure { sh 'kubectl get pods -o wide || true' }
        always { sh 'docker logout || true; docker image prune -af --filter "until=24h" || true' }
    }
}
