/*
 * CI/CD pipeline for the aws-three-tier-web-architecture-workshop app.
 *
 * Flow:
 *   - Pull Request  -> checkout, install, unit + integration tests, dependency scan
 *   - Merge to main -> tests + scans, build & push Docker images, deploy to staging
 *   - Production    -> requires manual approval, then deploys the same image
 *                      that was already tested and deployed to staging
 *
 * Required Jenkins credentials (Manage Jenkins > Credentials):
 *   - "registry-creds"        Username/Password -> your container registry
 *   - "staging-kubeconfig"    Secret file        -> kubeconfig for staging cluster
 *   - "prod-kubeconfig"       Secret file        -> kubeconfig for prod cluster
 *   - "slack-webhook-url"     Secret text        -> Slack incoming webhook URL
 *   - "notify-email"          Secret text        -> distribution list / email address
 *
 * Required Jenkins plugins: Docker Pipeline, Pipeline: Stage View,
 * Credentials Binding, Slack Notification, Email Extension, JUnit, HTML Publisher.
 *
 * Required tools on agents: docker, trivy (container + filesystem scanning),
 * npm/node, kubectl (or swap the deploy stages for your platform of choice).
 */

pipeline {
    agent any

    options {
        timestamps()
        // Never let a hung stage block the pipeline forever.
        timeout(time: 45, unit: 'MINUTES')
        // Don't run two deploys to the same environment concurrently.
        disableConcurrentBuilds()
        buildDiscarder(logRotator(numToKeepStr: '30'))
        ansiColor('xterm')
    }

    environment {
        REGISTRY        = 'your-registry.example.com'          // e.g. docker.io/yourorg, ECR URL, etc.
        IMAGE_APP_TIER  = "${REGISTRY}/ab3-app-tier"
        IMAGE_WEB_TIER  = "${REGISTRY}/ab3-web-tier"
        IMAGE_TAG       = "${env.GIT_COMMIT ? env.GIT_COMMIT.take(8) : env.BUILD_NUMBER}"
        // Postgres service used for integration tests only -- never real data.
        TEST_DB_HOST    = 'postgres'
        TEST_DB_NAME    = 'webappdb_test'
        TEST_DB_USER    = 'postgres'
        TEST_DB_PWD     = credentials('test-db-password') // dummy/local password, not prod creds
    }

    stages {

        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Install dependencies') {
            parallel {
                stage('app-tier') {
                    steps {
                        dir('application-code/app-tier') {
                            sh 'npm ci'
                        }
                    }
                }
                stage('web-tier') {
                    steps {
                        dir('application-code/web-tier') {
                            sh 'npm ci'
                        }
                    }
                }
            }
        }

        // ---- Runs on every PR, and again on main as a safety net ----
        stage('Unit tests') {
            steps {
                dir('application-code/app-tier') {
                    sh 'npm run test:unit -- --ci --reporters=default --reporters=jest-junit'
                }
                dir('application-code/web-tier') {
                    sh 'CI=true npm test -- --watchAll=false'
                }
            }
            post {
                always {
                    junit allowEmptyResults: true, testResults: 'application-code/**/junit.xml'
                }
            }
        }

        stage('Integration tests') {
            steps {
                // Spin up a throwaway Postgres container for integration tests
                // and tear it down afterwards, regardless of outcome.
                sh '''
                    docker run -d --rm --name ci-postgres-$BUILD_NUMBER \
                        -e POSTGRES_PASSWORD=$TEST_DB_PWD \
                        -e POSTGRES_DB=$TEST_DB_NAME \
                        -p 5433:5432 postgres:16-alpine
                    for i in $(seq 1 20); do
                        docker exec ci-postgres-$BUILD_NUMBER pg_isready -U postgres && break
                        sleep 2
                    done
                    docker exec -i ci-postgres-$BUILD_NUMBER psql -U postgres -d $TEST_DB_NAME \
                        < application-code/app-tier/schema.postgresql.sql
                '''
                dir('application-code/app-tier') {
                    withEnv([
                        'DB_HOST=localhost',
                        'DB_PORT=5433',
                        "DB_DATABASE=${TEST_DB_NAME}",
                        "DB_USER=${TEST_DB_USER}",
                        "DB_PWD=${TEST_DB_PWD}",
                        'DB_SSL=false'
                    ]) {
                        sh 'npm run test:integration'
                    }
                }
            }
            post {
                always {
                    sh 'docker stop ci-postgres-$BUILD_NUMBER || true'
                }
            }
        }

        // ---- Dependency vulnerability scan (SCA), runs on every PR too ----
        stage('Dependency vulnerability scan') {
            steps {
                dir('application-code/app-tier') {
                    sh 'npm audit --audit-level=high || true'
                    sh 'trivy fs --exit-code 1 --severity CRITICAL,HIGH --ignore-unfixed .'
                }
                dir('application-code/web-tier') {
                    sh 'npm audit --audit-level=high || true'
                    sh 'trivy fs --exit-code 1 --severity CRITICAL,HIGH --ignore-unfixed .'
                }
            }
        }

        // ---- Everything past this point only runs on main after merge ----
        stage('Build Docker images') {
            when { branch 'main' }
            steps {
                dir('application-code/app-tier') {
                    sh "docker build -t ${IMAGE_APP_TIER}:${IMAGE_TAG} -t ${IMAGE_APP_TIER}:latest ."
                }
                dir('application-code/web-tier') {
                    sh "docker build -t ${IMAGE_WEB_TIER}:${IMAGE_TAG} -t ${IMAGE_WEB_TIER}:latest ."
                }
            }
        }

        stage('Scan container images') {
            when { branch 'main' }
            steps {
                sh "trivy image --exit-code 1 --severity CRITICAL,HIGH --ignore-unfixed ${IMAGE_APP_TIER}:${IMAGE_TAG}"
                sh "trivy image --exit-code 1 --severity CRITICAL,HIGH --ignore-unfixed ${IMAGE_WEB_TIER}:${IMAGE_TAG}"
            }
        }

        stage('Push Docker images') {
            when { branch 'main' }
            steps {
                withCredentials([usernamePassword(credentialsId: 'registry-creds',
                                                   usernameVariable: 'REG_USER',
                                                   passwordVariable: 'REG_PWD')]) {
                    sh '''
                        echo "$REG_PWD" | docker login $REGISTRY -u "$REG_USER" --password-stdin
                        docker push ${IMAGE_APP_TIER}:${IMAGE_TAG}
                        docker push ${IMAGE_APP_TIER}:latest
                        docker push ${IMAGE_WEB_TIER}:${IMAGE_TAG}
                        docker push ${IMAGE_WEB_TIER}:latest
                        docker logout $REGISTRY
                    '''
                }
            }
        }

        stage('Deploy to staging') {
            when { branch 'main' }
            steps {
                withCredentials([file(credentialsId: 'staging-kubeconfig', variable: 'KUBECONFIG')]) {
                    sh '''
                        kubectl set image deployment/app-tier app-tier=${IMAGE_APP_TIER}:${IMAGE_TAG} -n staging
                        kubectl set image deployment/web-tier web-tier=${IMAGE_WEB_TIER}:${IMAGE_TAG} -n staging
                        kubectl rollout status deployment/app-tier -n staging --timeout=120s
                        kubectl rollout status deployment/web-tier -n staging --timeout=120s
                    '''
                }
            }
        }

        // ---- Gate: a human must approve before production is touched ----
        stage('Approve production deployment') {
            when { branch 'main' }
            steps {
                timeout(time: 24, unit: 'HOURS') {
                    input message: "Deploy ${IMAGE_TAG} to PRODUCTION?",
                          submitter: 'release-managers',
                          ok: 'Deploy'
                }
            }
        }

        stage('Deploy to production') {
            when { branch 'main' }
            steps {
                withCredentials([file(credentialsId: 'prod-kubeconfig', variable: 'KUBECONFIG')]) {
                    sh '''
                        kubectl set image deployment/app-tier app-tier=${IMAGE_APP_TIER}:${IMAGE_TAG} -n production
                        kubectl set image deployment/web-tier web-tier=${IMAGE_WEB_TIER}:${IMAGE_TAG} -n production
                        kubectl rollout status deployment/app-tier -n production --timeout=180s
                        kubectl rollout status deployment/web-tier -n production --timeout=180s
                    '''
                }
            }
        }
    }

    post {
        failure {
            script {
                withCredentials([string(credentialsId: 'notify-email', variable: 'NOTIFY_EMAIL')]) {
                    
                    emailext(
                        to: "${NOTIFY_EMAIL}",
                        subject: "FAILED: ${env.JOB_NAME} #${env.BUILD_NUMBER}",
                        body: "Pipeline failed on branch ${env.BRANCH_NAME}.\nDetails: ${env.BUILD_URL}"
                    )
                }
            }
        }
        always {
            cleanWs()
        }
    }
}
