# Changelog

All notable changes to this project are documented here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

### Removed

- **GitHub image publisher identities** for `agent-images`, `platform-services` and `github-broker`, with their federated credentials, `AcrPush` assignments and the `github_workflows` output. This repo now manages only the infrastructure needed to run the platform.
- **Scheduled platform stop workflow and its `platform_stop_mi` identity module.** It is internal development infrastructure, and GitHub ran the schedule a few hours to 16 hours late. The `platform_stop` output stays for the manual Make targets, without the workflow sign-in IDs.

## [0.3.0] - 2026-12-08

This release supports Kubernetes ServiceAccount authentication for workflow calls and provides the Key Vault mounts for GitHub OAuth sign-in. It retires unused Argo infrastructure while keeping the Kubernetes ServiceAccounts.

### Added

- **GitHub OAuth and session secrets** for platform-services, mounted from Key Vault with per-secret grants ([#68](https://github.com/flok-ai/infrastructure/pull/68)).
- **`run-reporter` ServiceAccount** for the workflow exit handler and a dedicated reviewer identity with access to the AI gateway key ([#61](https://github.com/flok-ai/infrastructure/pull/61), [#59](https://github.com/flok-ai/infrastructure/pull/59)).
- Container-scoped read/write access to `artifacts` for the local development service principal, alongside its `local-dev` access ([#69](https://github.com/flok-ai/infrastructure/pull/69)).
- Default-off `temporary_public_access` override for the shared Key Vault, Blob Storage and PostgreSQL services ([#51](https://github.com/flok-ai/infrastructure/pull/51)).

### Changed

- **Platform-services validates callers through Kubernetes TokenReview and pod lookup** ([#55](https://github.com/flok-ai/infrastructure/pull/55)).
- Updated GitHub OIDC subjects after the move to `flok-ai` and granted the broker release workflow permission to import existing images in ACR ([#44](https://github.com/flok-ai/infrastructure/issues/44), [#58](https://github.com/flok-ai/infrastructure/pull/58)).
- Scheduled platform shutdown for 20:17 Munich time and scoped Azure OIDC permissions to the stop jobs ([#52](https://github.com/flok-ai/infrastructure/pull/52), [#50](https://github.com/flok-ai/infrastructure/pull/50)).
- **Destroy protection** for the shared Key Vault, PostgreSQL server, and persistent Blob Storage resources ([#50](https://github.com/flok-ai/infrastructure/pull/50)).

### Removed

- **Platform-services HMAC and admin-token mounts and grants, plus the foreman workload identity**. The foreman ServiceAccount remains for run registration ([#56](https://github.com/flok-ai/infrastructure/pull/56)).
- **Unused Argo infrastructure**, including its PostgreSQL database, artifact storage account and container, and Azure workload identities. The `workflow` database, application artifacts and Argo ServiceAccounts are retained ([#71](https://github.com/flok-ai/infrastructure/pull/71), [#72](https://github.com/flok-ai/infrastructure/pull/72)).
- **Retired shared GitHub PAT** from the Key Vault bootstrap script ([#53](https://github.com/flok-ai/infrastructure/pull/53)).

### Upgrade notes

- **Apply the PostgreSQL migration first** if Terraform still tracks `workflow` at `module.shared.azurerm_postgresql_flexible_server_database.dbs["workflow"]`. Use the shared-module configuration from [the PostgreSQL migration commit](https://github.com/flok-ai/infrastructure/commit/f4ce0670e4801e14f33af9e64459b6a4f28456d1). The plan should move `workflow` and destroy only the unused `argo` database. Verify that `workflow` still exists before upgrading.
- Switch platform-services and workflows to projected ServiceAccount tokens before removing the old HMAC credentials. Follow the [ADR-017 cutover instructions at the cleanup commit](https://github.com/flok-ai/infrastructure/blob/9b381cdad6a82c63b7de7d169484812f5ad89c31/docs/deployment.md#retire-hmac-credentials-after-adr-017-cutover).
- Before planning the sign-in grants, run `make init-kv-secrets` and populate the three OAuth and session secrets in Key Vault. See [deployment setup](docs/deployment.md#after-apply--manual-steps).
- With AKS running, review a full plan for the Argo storage retirement. Expect the retained artifacts account, container and deployer grant to move addresses, with the Argo account and container removed. See the [Argo retirement checks](README.md#unverified).

## [0.2.0] - 2026-11-20

Relicensed for the move to [flok](https://github.com/flok-ai).

### Changed

- License changed from MIT to the GNU Affero General Public License v3.0 only (AGPL-3.0-only). Copies, modified versions and network deployments must keep the attribution in `NOTICE`. Versions up to and including 0.1.0 remain MIT.

### Added

- `NOTICE` with the attribution term, `REUSE.toml` and `CONTRIBUTING.md`.

## [0.1.0] - 2026-11-20

Initial release: Terraform for the platform on Azure, deployed and verified. Every component runs on short-lived, scoped credentials.

### Added

- AKS cluster with networking, shared services (Key Vault, storage, PostgreSQL, registry) and workload identities ([#1](https://github.com/julie-ng/ai-native-sdlc-infrastructure/pull/1), [#9](https://github.com/julie-ng/ai-native-sdlc-infrastructure/pull/9)).
- Cilium network policy blocking the cloud metadata endpoint (IMDS) from agent pods ([#10](https://github.com/julie-ng/ai-native-sdlc-infrastructure/pull/10)).
- Namespaces and other security-relevant values as variables, visible to reviews ([#12](https://github.com/julie-ng/ai-native-sdlc-infrastructure/pull/12)).
- Cost control: GitHub workflow stopping AKS and PostgreSQL daily and on demand ([#15](https://github.com/julie-ng/ai-native-sdlc-infrastructure/pull/15)).
- Local development service principal for user delegation SAS testing ([#17](https://github.com/julie-ng/ai-native-sdlc-infrastructure/pull/17)).
- Key Vault secret initialization and reset scripts ([#21](https://github.com/julie-ng/ai-native-sdlc-infrastructure/pull/21)).
- Argo Workflows installation with least-privilege RBAC ([#24](https://github.com/julie-ng/ai-native-sdlc-infrastructure/pull/24)).
- Trusted `foreman` identity for creating runs ([#22](https://github.com/julie-ng/ai-native-sdlc-infrastructure/pull/22)).
- Per-role agent identities with secret-scoped Key Vault grants, mounted through the CSI driver ([#25](https://github.com/julie-ng/ai-native-sdlc-infrastructure/pull/25), [#27](https://github.com/julie-ng/ai-native-sdlc-infrastructure/pull/27)).
- Platform services secrets and database grants ([#30](https://github.com/julie-ng/ai-native-sdlc-infrastructure/pull/30), [#32](https://github.com/julie-ng/ai-native-sdlc-infrastructure/pull/32)).
- GitHub token broker infrastructure: App key mount, TokenReview and pod-lookup RBAC, registry push identity ([#37](https://github.com/julie-ng/ai-native-sdlc-infrastructure/pull/37)).
- Identity diagrams and a verification log of every check run against Azure ([#34](https://github.com/julie-ng/ai-native-sdlc-infrastructure/pull/34), [#35](https://github.com/julie-ng/ai-native-sdlc-infrastructure/pull/35), [#40](https://github.com/julie-ng/ai-native-sdlc-infrastructure/pull/40)).

### Removed

- Shared GitHub token (PAT) from agent secret mounts and Key Vault grants; agents get GitHub tokens from the broker ([#39](https://github.com/julie-ng/ai-native-sdlc-infrastructure/pull/39)).

[0.3.0]: https://github.com/flok-ai/infrastructure/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/julie-ng/ai-native-sdlc-infrastructure/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/julie-ng/ai-native-sdlc-infrastructure/releases/tag/v0.1.0
