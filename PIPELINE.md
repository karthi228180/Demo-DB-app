# Jenkins pipeline

`Jenkinsfile` at the repo root implements the pipeline as a **multibranch
Jenkins Pipeline job** (so `when { branch 'main' }` correctly distinguishes
PR/feature branches from `main`).

## What runs when

| Trigger                  | Stages that run                                                                 |
|---------------------------|-----------------------------------------------------------------------------------|
| PR opened / updated       | Checkout -> Install -> Unit tests -> Integration tests -> Dependency scan        |
| Merge to `main`           | All of the above, **plus** Build images -> Scan images -> Push -> Deploy staging |
| After staging deploy      | Manual approval gate (`input` step, restricted to the `release-managers` group)  |
| After approval            | Deploy to production                                                             |

## Security choices baked in
- **No secrets in the Jenkinsfile.** Registry creds, kubeconfigs, Slack
  webhook, and notification email are all pulled from Jenkins Credentials
  at runtime via `withCredentials`/`credentials()`.
- **Parameterized deploys only** to environments the pipeline is explicitly
  authorized for (`staging` then `production`) -- no ad hoc `kubectl apply`.
- **Trivy** scans both the dependency tree (`trivy fs`) and the built
  container images (`trivy image`) for CRITICAL/HIGH CVEs and **fails the
  build** if any are found (adjust `--severity` / add `--ignore-unfixed`
  exceptions as your team's policy requires).
- **Manual approval gate** before production, restricted to a named
  Jenkins permission group (`submitter: 'release-managers'`), with a
  24-hour timeout so stale builds don't sit around waiting forever.
- **`disableConcurrentBuilds()`** so two pipeline runs can't race to deploy
  the same environment.
- Workspace is cleaned after every run (`cleanWs()`), and the throwaway
  integration-test Postgres container is always stopped (`post { always }`).

## One-time setup checklist
1. Create a **Multibranch Pipeline** job pointing at your repo (this makes
   `env.BRANCH_NAME` and the PR-vs-main distinction work automatically).
2. Add these credentials in Jenkins (Manage Jenkins > Credentials):
   - `registry-creds` (Username/Password) -- your Docker registry
   - `staging-kubeconfig` / `prod-kubeconfig` (Secret file)
   - `slack-webhook-url` (Secret text)
   - `notify-email` (Secret text)
   - `test-db-password` (Secret text) -- a throwaway password used only for
     the disposable CI Postgres container, never a real credential
3. Install plugins: Docker Pipeline, Credentials Binding, Pipeline: Input
   Step, Slack Notification (or just curl, as used here), Email Extension,
   JUnit.
4. Make sure build agents have `docker`, `trivy`, `node`/`npm`, and
   `kubectl` available (or swap the `kubectl` calls in the deploy stages
   for your actual deploy tooling -- ECS, Helm, Terraform, etc.).
5. Update `REGISTRY` in the `environment {}` block to your real registry.
6. Create a `release-managers` permission group in Jenkins and add whoever
   should be allowed to approve production deploys.

## Extending it
- Swap the `kubectl set image` deploy steps for `helm upgrade`,
  `terraform apply`, or `aws ecs update-service` if that's your actual
  deployment mechanism -- the surrounding stage structure (build -> scan ->
  push -> staging -> approve -> prod) stays the same.
- If you want SonarQube/CodeQL static analysis in addition to Trivy, add it
  as another stage before "Build Docker images".
