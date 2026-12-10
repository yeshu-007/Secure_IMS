# Secure IMS security assessment

Assessment date **10 December 2026**. Repository **yeshu-007/Secure_IMS**. The checked-out application is the Inventory Management System in `secure-v2/`.

| Implementation | Status | Evidence | Findings or remaining issues |
| --- | --- | --- | --- |
| Docker Compose (A1) | Configured. Compose interpolation passed. Runtime blocked. | [Compose configuration](../compose.yml), [execution output](docker/execution.txt) | Docker Desktop's Linux engine denied access. Container startup, database connectivity, and inventory operations remain unverified. |
| GitHub Actions | Configured. YAML, trigger names, report upload conditions, and gate dependencies parsed locally. | [Workflow](../.github/workflows/security.yml), [local workflow check](github-actions/workflow-check.txt) | GitHub returned no push workflow runs for the checked-out commit. The new workflow is local and awaits its first GitHub run. |
| Semgrep | Configured. Local scan blocked. | [Execution output](semgrep/execution.txt) | The Semgrep executable failed to open a socket. Findings unavailable. |
| OWASP ZAP | Configured for a passive, unauthenticated baseline. Local startup blocked. | [Baseline rules](../.github/zap-baseline.conf), [execution output](zap/execution.txt) | Docker denied access before the scanner started. Findings unavailable. |
| TruffleHog | Configured for source and history. Local startup blocked. | [Scan wrapper](../scripts/scan-secrets.sh), [execution output](trufflehog/execution.txt) | Docker denied access before the scanner started. Findings unavailable. |
| Trivy (A2) | Assessment attempted. All three targets incomplete. | [A2 execution status](trivy/assessment-report.md) | Docker blocked image access and Trivy startup. Frontend, backend, and filesystem counts and CSVs are unavailable. |
| Terraform (A3) | Fourteen AWS resource declarations. Formatting passed. Provider-backed validation failed. | [Validation JSON](terraform/validation.json), [providers](terraform/providers.txt), [version](terraform/version.txt), [resource inventory](../README.md#terraform-configuration-and-validation-a3) | Registry DNS resolution prevented provider installation. Terraform reported `valid: false`, one missing-provider error, and zero warnings. |

## Tools and configuration

Node.js 26.13.1 and npm 12.2.3 were available locally. The application containers and GitHub runner use Node.js 22. Docker Compose was 5.7.1. Terraform was 1.17.3. Scanner versions could not be collected because Semgrep and the scanner containers could not start.

The Terraform configuration uses a private EC2 instance, encrypted root volume, IMDSv2, and S3 public access blocking. S3 access logging, S3 versioning, and VPC flow logs are outside the 14-resource baseline. The IAM role is defined without an EC2 instance profile. No infrastructure was provisioned.

npm registry DNS resolution prevented lockfile generation. Until reviewed lockfiles are available, Docker and CI resolve dependencies based on the repository's package manifests. Report helpers passed checks for redaction, severity aggregation, and CSV formula escaping using synthetic input.

## Remaining verification

- In a PowerShell session with Docker Desktop access, run the Compose startup and inventory smoke test. Then run the Trivy assessment and confirm the generated CSV totals against the actual JSON.
- With DNS access to the Terraform registry and provider downloads, rerun the validation script and retain the resulting lockfile.
- After review and an authorized push, verify all four Actions jobs and download the scanner artifacts. Treat each unresolved scan as pending evidence.
