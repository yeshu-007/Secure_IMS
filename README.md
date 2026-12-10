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
| Final Security Gate | Results of all three scanner jobs | Any required job fails, is cancelled, or is skipped |

The job creates its own test database connection string and a fresh JWT key. The current workflow requires zero GitHub Secrets. ZAP covers anonymously reachable pages and passive response checks. Its health probe verifies frontend-to-API routing. Authenticated inventory functionality needs a separate smoke test using disposable records. Scanner reports can be downloaded from a workflow run's **Artifacts** section.

To run Semgrep locally from PowerShell with the Semgrep CLI installed:

```powershell
New-Item -ItemType Directory -Force security-reports/semgrep | Out-Null
$env:SEMGREP_SEND_METRICS = 'off'
semgrep scan --config p/javascript --config secure-v2/semgrep-rules --strict --exclude node_modules --exclude dist --exclude build --exclude '.*env*' --exclude package-lock.json --json-output security-reports/semgrep/semgrep-report.json --text-output security-reports/semgrep/semgrep-report.txt secure-v2/backend secure-v2/frontend
```

Run the TruffleHog wrapper from Git Bash with Docker and Python 3 available. It retains detector metadata and discards raw values before writing reports.

```bash
bash scripts/scan-secrets.sh
```

For a local passive baseline, point Compose at a disposable test database, bring it up, and run the scanner from PowerShell on the Compose network. Reports are written to `security-reports/zap/`. The CI job additionally evaluates High-risk counts in the JSON report.

```powershell
$zapReports = New-Item -ItemType Directory -Force security-reports/zap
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

The script uses the `trivy-cache` Docker volume, exports both images to temporary TAR archives, and scans the archives and the project filesystem. It generates JSON, text, two CSVs, and an assessment in `security-reports/trivy/` when scans complete. Incomplete targets are omitted from severity totals. Secret matches are reduced to detector metadata. Review generated findings privately before sharing. The image scans include every severity and unfixed vulnerabilities. The filesystem scan also covers secrets and misconfigurations.

## Terraform configuration and validation (A3)

Use Terraform 1.6 or newer. From the repository root:

```powershell
./scripts/validate-terraform.ps1
```

The script runs `terraform init -backend=false`, formatting, and validation locally. It saves Terraform version, provider requirements, and actual `terraform validate -json` output under `security-reports/terraform/`. Provider installation requires access to the Terraform registry and provider download host. Keep the generated `.terraform.lock.hcl` in version control when initialization succeeds.

| Proposed AWS resource | Count |
| --- | ---: |
| VPC | 1 |
| Subnets | 2 |
| Internet gateway | 1 |
| Route tables | 2 |
| Route table associations | 2 |
| Security group | 1 |
| EC2 instance | 1 |
| IAM role | 1 |
| Inline IAM policy | 1 |
| S3 bucket | 1 |
| S3 public access block | 1 |
| **Total** | **14** |

The EC2 configuration uses the private subnet, encrypted root storage, and IMDSv2. The baseline omits VPC flow logs, S3 versioning, and S3 access logging. The IAM role and policy are defined independently of EC2 because an instance profile would add a fifteenth resource. The proposed private instance has no internet default route, application bootstrap, or edge service. Treat this as a validation-only configuration. The faculty's insecure examples were adapted to use tighter defaults for SSH, exposed service ports, IAM, and S3 public access.

## Reports and troubleshooting

See [the current execution summary](security-reports/security-summary.md) for verified checks and outstanding evidence. Scanner outputs and Terraform evidence are Git-ignored by default. Review selected files before distributing them.

- Docker access denied: open Docker Desktop, confirm it uses Linux containers, and run `docker info` in regular PowerShell. If it still fails, verify your account can access the Docker Desktop engine.
- Backend unhealthy: verify the test database address, access rules, and credentials. Check the Compose log privately.
- Dependency or provider download fails: verify DNS and access to npm and Terraform registries. Re-run dependency installation or `./scripts/validate-terraform.ps1`.
- Semgrep `socketpair` permission error: run it in a regular terminal or on the GitHub Ubuntu runner.
