# Secure IMS

Inventory Management System with a React frontend, an Express API, and MongoDB. Register a test user, sign in, and manage that user's inventory. The application lives under `secure-v2/`.

## Run with Docker Compose (A1)

Prerequisites are Git, Docker Desktop with Linux containers and Docker Compose, and a reachable development MongoDB database. Use Docker Desktop's regular PowerShell terminal for local execution.

1. Copy `.env.example` to `.env`. Set `MONGO_URI` to your development database connection URI. Generate `JWT_SECRET` with `node -e "console.log(require('node:crypto').randomBytes(32).toString('hex'))"` and keep it in your local `.env`. The API requires a secret of at least 32 bytes. Use a dedicated database and a least-privilege database user. With Atlas, allow connections from your machine's outbound IP. For MongoDB running on the Windows host, use `host.docker.internal` in the URI and ensure MongoDB accepts connections from Docker Desktop.
2. Verify and start the project.

   ```powershell
   docker info --format '{{.ServerVersion}}'
   docker compose config --quiet
   docker compose up --build -d --wait
   docker compose ps
   docker image ls 'secure-ims-*'
   Invoke-RestMethod http://127.0.0.1:8080/api/health
   ```

3. Open [the local application](http://127.0.0.1:8080), create a disposable account, sign in, and create and delete a test product. Substitute your configured `FRONTEND_PORT` in both URLs if you changed it.
4. Use `docker compose logs --tail 100` to diagnose startup errors. Keep the logs private because database errors can include connection details. Use `docker compose down` to stop the stack.

Nginx serves the built frontend and forwards same-origin `/api/` requests to the backend. The Compose stack uses an external MongoDB instance. The API starts listening after Mongoose connects. Compose validates the configuration without printing expanded secrets via `config --quiet`.

At the time of setup, the app had no npm lockfiles. When npm registry access is available, run `npm.cmd install --package-lock-only --ignore-scripts --no-audit --no-fund` in each app directory and review the generated lockfiles. Docker and CI use `npm ci` when a lockfile exists and use `npm install` otherwise.

## Run the hardened Docker stack (A6)

Run these commands in PowerShell from the repository root:

```powershell
node scripts/prepare-container-secrets.mjs
./scripts/verify-container-hardening.ps1 -Start
```

Open [the hardened IMS](http://127.0.0.1:8080). If port 8080 is already in use, set `$env:HARDENED_FRONTEND_PORT = '8081'` before running verification. The script builds and leaves the three services running, then writes configuration and runtime evidence to `security-reports/after/hardening/`.

The hardened stack uses its own MongoDB volumes and a database-scoped `readWrite` app account. MongoDB creates this user only when initializing a new data volume. The secret preparation script reuses existing files to keep their passwords in sync with the initialized database. Keep `secrets/hardened/` private and back it up securely if you need the database later.

Stop the hardened stack with `docker compose -f compose.hardened.yml down`. This preserves its named database volumes. For local development, Vite proxies `/api` to `http://127.0.0.1:5000`. Set `IMS_API_PROXY_TARGET` in the frontend's local `.env` to use another backend address.

## Security workflow

To run container startup and all assessments from one PowerShell command, use:

```powershell
./scripts/run-security.ps1
```

The runner builds the app with a disposable MongoDB container on a private Compose network, runs Semgrep with JavaScript and project rules, ZAP passive baseline, TruffleHog, Trivy, and Terraform validation, and writes reports and execution logs under `security-reports/`. It continues after a failed tool and exits nonzero if a stage fails. The standard `compose.yml` startup still uses your configured database.

[DevSecOps Security Pipeline](.github/workflows/security.yml) runs on push, pull request, and manual dispatch.

| Job | Scope | When it blocks |
| --- | --- | --- |
| Semgrep SAST | JavaScript rules and the repository's existing IMS rules against frontend and backend source | ERROR, HIGH, or CRITICAL findings, scanner errors, or missing reports |
| TruffleHog | Checked-out source and Git history with verified detectors | Verified findings, scanner errors, or missing reports |
| OWASP ZAP | Passive baseline on the built frontend through Nginx, using a disposable MongoDB service | Configured required header findings, any High-risk alert, scanner errors, or missing reports |
| Trivy | Build both IMS images and save CycloneDX inventories | High or Critical vulnerabilities, scanner or build failures |
| Checkov | Compare infrastructure/before and infrastructure/after | Failed after checks, empty scans, parsing or execution errors |
| Kubernetes | Trivy on k8s/ when manifests exist, otherwise record missing coverage | High or Critical misconfigurations or scan errors |
| Final Security Gate | Results of all six jobs | Any required job fails, is cancelled, or is skipped |

Download `final-security-evidence` for the reports and job outcomes. Set the repository variable `PUBLISH_IMAGES=true` to publish the scanned IMS images to GHCR after a successful gate on a push to main.

Run [AWS Cloud Security Assessment](.github/workflows/cloud-security.yml) manually. Select the region and label each snapshot before or after actual AWS changes. Configure `AWS_ROLE_ARN` in the `cloud-security` GitHub environment with an AWS audit role that trusts GitHub OIDC for this repository and environment. Restrict access to the environment and reports. The AWS artifact expires after one day.

The job creates its own test database connection string and a fresh JWT key. The current workflow requires zero GitHub Secrets. ZAP covers anonymously reachable pages and passive response checks. Its health probe verifies frontend-to-API routing. Authenticated inventory functionality needs a separate smoke test using disposable records. Scanner reports can be downloaded from a workflow run's **Artifacts** section.

To run Semgrep locally from PowerShell with the Semgrep CLI installed:

```powershell
New-Item -ItemType Directory -Force security-reports/after/semgrep | Out-Null
$env:SEMGREP_SEND_METRICS = 'off'
<<<<<<< HEAD
semgrep scan --config p/javascript --config secure-v2/semgrep-rules --strict --exclude node_modules --exclude dist --exclude build --exclude '.*env*' --exclude package-lock.json --json-output security-reports/after/semgrep/semgrep-report.json --text-output security-reports/after/semgrep/semgrep-report.txt secure-v2/backend secure-v2/frontend
=======
semgrep scan --config p/javascript --config secure-v2/semgrep-rules --strict --exclude node_modules --exclude dist --exclude build --exclude '.*env*' --exclude package-lock.json --json-output security-reports/semgrep/semgrep-report.json --text-output security-reports/semgrep/semgrep-report.txt secure-v2/backend secure-v2/frontend
>>>>>>> 4f202ea3bf6269ea6c6940dc3abfea6aa4458f4d
```

Run the TruffleHog wrapper from Git Bash with Docker and Python 3 available. It retains detector metadata and discards raw values before writing reports.

```bash
bash scripts/scan-secrets.sh
```

For a local passive baseline, point Compose at a disposable test database, bring it up, and run the scanner from PowerShell on the Compose network. Reports are written to `security-reports/after/zap/`. The CI job additionally evaluates High-risk counts in the JSON report.

```powershell
$zapReports = New-Item -ItemType Directory -Force security-reports/after/zap
Copy-Item .github/zap-baseline.conf $zapReports.FullName
$frontend = docker compose ps -q frontend
$network = docker inspect --format '{{range $name, $settings := .NetworkSettings.Networks}}{{$name}}{{end}}' $frontend
docker run --rm --network $network --mount "type=bind,src=$($zapReports.FullName),dst=/zap/wrk" ghcr.io/zaproxy/zaproxy:stable zap-baseline.py -t http://frontend:8080 -c baseline.conf -r zap-report.html -J zap-report.json -w zap-report.md -I
```

## Trivy assessment (A2)

Build the Compose images first. From the repository root, run with Python 3.10+ and a working Docker engine:

```powershell
docker compose build
python scripts/assess-trivy.py
```

The script uses the `trivy-cache` Docker volume, exports both images to temporary TAR archives, and scans the archives and the project filesystem. It generates JSON, text, two CSVs, and an assessment in `security-reports/after/trivy/current/` when scans complete. Incomplete targets are omitted from severity totals. Secret matches are reduced to detector metadata. Review generated findings privately before sharing. The image scans include every severity and unfixed vulnerabilities. The filesystem scan also covers secrets and misconfigurations.

## Terraform configuration and validation (A3)

The original IMS configuration is in `infrastructure/before/`. The validation script targets the remediated configuration in `infrastructure/after/`.

Use Terraform 1.6 or newer from the repository root.

```powershell
./scripts/validate-terraform.ps1
```

The script runs `terraform init -backend=false`, formatting, and validation locally. It saves Terraform version, provider requirements, and actual `terraform validate -json` output under `security-reports/after/terraform/`. Provider installation requires access to the Terraform registry and provider download host. Keep the generated `.terraform.lock.hcl` in version control when initialization succeeds.

The remediated configuration uses private EC2 networking, an IAM instance profile, VPC flow logs, and encrypted S3 buckets with replication. Set `web_security_group_id` to allow the existing web tier to reach the backend on port 5000. By default, the backend accepts no inbound traffic.

## Reports and troubleshooting

See [the current execution summary](security-reports/security-summary.md) for verified checks and outstanding evidence. Scanner outputs and Terraform evidence are Git-ignored by default. Review selected files before distributing them.

- Docker access denied: open Docker Desktop, confirm it uses Linux containers, and run `docker info` in regular PowerShell. If it still fails, verify your account can access the Docker Desktop engine.
- Backend unhealthy: verify the test database address, access rules, and credentials. Check the Compose log privately.
- Dependency or provider download fails: verify DNS and access to npm and Terraform registries. Re-run dependency installation or `./scripts/validate-terraform.ps1`.
- Semgrep `socketpair` permission error: run it in a regular terminal or on the GitHub Ubuntu runner.

## Compare containers in Docker Desktop

From the project root, run `python scripts/run-docker-comparison.py` with Python 3.12+, Node, Git, PowerShell and Docker Desktop. Use `--validate` to check both Compose files without starting services.

The script compares commit 66b3c74 with the hardened working tree. It runs the project Semgrep rules, Trivy image and filesystem scans, Compose health checks and a passive ZAP baseline. The hardened run also checks runtime controls on localhost port 18080. Each test uses a separate temporary database. Cleanup removes the test containers and volumes. Images and the Trivy cache remain.

Check `security-reports/{before,after}/docker/rerun-exit-codes.json` first. Zero means the command completed successfully. Review findings separately. Missing steps or nonzero codes mean older files may remain. Look under each phase in `trivy/rerun`, `semgrep/rerun.json`, `docker/runtime.json` and `zap/rerun`. The hardened verification writes `after/hardening/runtime-status.json`. This command does not access AWS.
