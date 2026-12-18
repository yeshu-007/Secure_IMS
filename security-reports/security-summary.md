# Historical Secure IMS assessment

See [the updated comparison](before-after.md) for current local checks and the saved AWS exports.

Assessment date **10 December 2026**. Repository **yeshu-007/Secure_IMS**. The checked-out application is the Inventory Management System in `secure-v2/`.

| Implementation | Status | Evidence | Findings or remaining issues |
| --- | --- | --- | --- |
| Docker Compose (A1) | Configured. Compose interpolation passed. Runtime blocked. | [Compose configuration](../compose.yml), [execution output](before/docker/execution.txt) | Docker Desktop's Linux engine denied access. Container startup, database connectivity, and inventory operations remain unverified. |
| GitHub Actions | Remote run completed. Final gate failed. | [Run 48473940892](https://github.com/yeshu-007/Secure_IMS/actions/runs/48473940892), [local workflow check](after/github-actions/legacy/workflow-check.txt) | Semgrep failed on an invalid YAML rule. The rule is fixed locally and awaits a new GitHub run. |
| Semgrep | GitHub scan failed before analysis. Local scan blocked. | [GitHub evidence](before/github-actions/run-48473940892/semgrep.txt), [local execution](before/semgrep/execution.txt) | The custom rule is now valid YAML. The local runtime failed to open a socket. Findings remain unavailable. |
| OWASP ZAP | GitHub passive baseline passed. Local startup blocked. | [GitHub evidence](before/github-actions/run-48473940892/zap.txt), [local execution](before/zap/execution.txt) | 0 High-risk alerts and 4 warning categories in the GitHub scan. |
| TruffleHog | GitHub source and history scan passed. Local startup blocked. | [GitHub evidence](before/github-actions/run-48473940892/trufflehog.txt), [local execution](before/trufflehog/execution.txt) | 0 verified secret findings in the GitHub scan. |
| Trivy (A2) | Automated assessment attempted. Scan targets incomplete. | [A2 Word report](before/trivy/A2_Trivy_Report.docx), [Trivy execution](before/trivy/execution.txt) | Docker blocked image access and Trivy startup. Frontend, backend, assessment database, and filesystem counts and CSVs are unavailable. |
| Terraform (A3) | Fourteen AWS resource declarations. Formatting passed. Provider-backed validation failed. | [Validation JSON](after/terraform/legacy/validation.json), [providers](after/terraform/legacy/providers.txt), [version](after/terraform/legacy/version.txt), [resource inventory](../README.md#terraform-configuration-and-validation-a3) | Registry DNS resolution prevented provider installation. Terraform reported `valid: false`, one missing-provider error, and zero warnings. |

## Tools and configuration

Node.js 26.13.1 and npm 12.2.3 were available locally. The application containers and GitHub runner use Node.js 22. Docker Compose was 5.7.1. Terraform was 1.17.3. Scanner versions could not be collected because Semgrep and the scanner containers could not start.

The Terraform configuration uses a private EC2 instance, encrypted root volume, IMDSv2, and S3 public access blocking. S3 access logging, S3 versioning, and VPC flow logs are outside the 14-resource baseline. The IAM role is defined without an EC2 instance profile. No infrastructure was provisioned.

npm registry DNS resolution prevented lockfile generation. Until reviewed lockfiles are available, Docker and CI resolve dependencies based on the repository's package manifests. Report helpers passed checks for redaction, severity aggregation, and CSV formula escaping using synthetic input.

## Remaining verification

- In a PowerShell session with Docker Desktop access, run the Compose startup and inventory smoke test. Then run the Trivy assessment and confirm the generated CSV totals against the actual JSON.
- With DNS access to the Terraform registry and provider downloads, rerun the validation script and retain the resulting lockfile.
- Re-run Actions on the fixed Semgrep rule after an authorized push. All three original scanner artifacts are available from [run 48473940892](https://github.com/yeshu-007/Secure_IMS/actions/runs/48473940892). DNS blocked copying the artifact ZIP files to this workspace, so the local evidence contains relevant job log lines.
