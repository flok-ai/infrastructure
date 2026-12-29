# flok infrastructure

[![Maintainability](https://qlty.sh/gh/flok-ai/projects/infrastructure/maintainability.svg)](https://qlty.sh/gh/flok-ai/projects/infrastructure)

Terraform for [flok](https://github.com/flok-ai) on Azure: one AKS cluster plus the backing services it needs. Single environment (dev).

> [!IMPORTANT]
> All infrastructure modules were deployed successfully by the human developer on 2026-10-22. Argo hello-world succeeded on 2026-11-05. The agent workflow ran end to end on 2026-11-11, and the GitHub token broker was verified live on 2026-11-18. Agents verify offline only; see [Unverified](#unverified).

## Docs

- [Deployment](./docs/deployment.md) — prerequisites, apply order, start/stop, Argo install, manual steps
- [Decisions](./docs/decisions-log.md) — decision log for this repo
- [Workload integration](./docs/workload-integration.md) — ServiceAccounts, labels and secret mounts that workloads in other repos must use
- [Monitoring costs](./docs/monitoring.md) — Container Insights collection and cost controls
- [Verification log](./docs/verification-log.md) — checks completed by the human developer
- [Inventory](./docs/inventory.md) — resource groups and conventions from the earlier cloudkube repos this is based on

## What gets deployed

### Modules

Applied one at a time, in this order. Each depends on the outputs of the ones before it.

| # | Module | Resource group | Creates |
|---|---|---|---|
| 1 | [`networking`](./modules/networking/) | `ai-sdlc-networking-rg` | VNet, subnets, static IPs |
| 2 | [`shared`](./modules/shared/) | `ai-sdlc-shared-rg` | PostgreSQL, Blob Storage, Key Vault, ACR, Log Analytics, local-dev service principal |
| 3 | [`identities`](./modules/identities/) | `ai-sdlc-identities-rg` | Managed identities that outlive the cluster, and their role assignments |
| 4 | [`cluster`](./modules/cluster/) | `ai-sdlc-cluster-rg` | AKS, workload identity federation, Container Insights, cluster-admin role assignment |
| 5 | [`kubernetes`](./modules/kubernetes/) | — | Namespaces, ServiceAccounts, RBAC, NetworkPolicy, SecretProviderClasses, monitor agent ConfigMap |
| 6 | [`platform_stop_mi`](./modules/platform_stop_mi/) | `ai-sdlc-identities-rg` (existing) | GitHub OIDC identity that stops AKS and PostgreSQL |

Resource group names carry no random suffix. AKS creates its own node resources in `ai-sdlc-aks-managed-rg`. Globally unique names and the cluster carry a random 4-character `{suffix}`, kept in state.

### Azure resources

| Resource | Name | Module | Configuration |
|---|---|---|---|
| Virtual network | `ai-sdlc-vnet` | networking | `10.0.0.0/16` |
| Subnet | `aks-nodes-subnet` | networking | `10.0.0.0/22`, nodes only; service endpoints for Key Vault and Storage |
| Subnet | `AzureFirewallSubnet` | networking | `10.0.8.0/26`, reserved; no firewall deployed |
| Public IP | `ai-sdlc-egress-ip` | networking | Cluster outbound (load balancer) |
| Public IP | `ai-sdlc-ingress-ip` | networking | Reserved, unused |
| PostgreSQL Flexible Server | `ai-sdlc-{suffix}-psql` | shared | v17, Burstable B1ms, North Europe, Entra-only auth; database `workflow` |
| Storage account | `aisdlc{suffix}artifacts` | shared | Containers `artifacts`, `local-dev`; shared keys off |
| Key Vault | `ai-sdlc-{suffix}-kv` | shared | RBAC mode; secret values added manually, never in Terraform |
| Container registry | `aisdlc{suffix}cr` | shared | Basic SKU, admin user off |
| Log Analytics workspace | `ai-sdlc-log-analytics` | shared | North Europe, 30-day retention, 0.1 GB/day cap; see [monitoring costs](./docs/monitoring.md) |
| Entra app + service principal | `ai-sdlc-local-dev` | shared | Runs the artifact service from a laptop; credential created manually |
| AKS cluster | `ai-sdlc-{suffix}-cluster` | cluster | Free tier; Entra ID + Azure RBAC, local accounts off; OIDC issuer and workload identity; Azure CNI Overlay with Cilium; Key Vault CSI add-on |
| Data collection rule | `MSCI-northeurope-{cluster}` | cluster | Container Insights: `ContainerLogV2`, `KubeEvents`, `KubePodInventory` |
| Managed identities | 11, see [Identity and access model](#identity-and-access-model-iam) | identities, platform_stop_mi | User-assigned |
| Role assignments | see [Identity and access model](#identity-and-access-model-iam) | shared, identities, cluster, platform_stop_mi | Scoped to the narrowest resource |

### Network access

| Range | Use |
|---|---|
| `10.0.0.0/16` | VNet |
| `10.0.0.0/22` | `aks-nodes-subnet` — nodes only |
| `10.0.8.0/26` | `AzureFirewallSubnet` — reserved, no firewall |
| `10.244.0.0/16` | Pods (CNI Overlay with Cilium, outside VNet) |
| `172.16.0.0/16` | Kubernetes services; DNS `172.16.0.10` |

| Service | Access |
|---|---|
| Key Vault, the artifacts storage account | Public endpoint, default deny. Allow AKS subnet via service endpoint and `admin_ip_ranges`; trusted Azure service bypass is also enabled. Authentication and role assignments still apply. |
| PostgreSQL | Public endpoint, firewall: cluster egress IP, `admin_ip_ranges`. Flexible Server has no service endpoint support. Public endpoint does not imply public-internet routing between Azure services; see [Microsoft global network](https://learn.microsoft.com/en-us/azure/networking/microsoft-global-network). |
| ACR | Public endpoint. Basic SKU has no network rules. Kubelet pulls; only the three GitHub push identities can push. |

Egress: all cluster outbound traffic leaves via `ai-sdlc-egress-ip`. No egress filtering, except IMDS for `agents`.

### Node pools

| Pool | VM size | Minimum nodes | Maximum nodes |
|---|---|---:|---:|
| `system` | `Standard_D2s_v5` | 1 | 2 |
| `platform` | `Standard_D2s_v5` | 1 | 2 |
| `agents` | `Standard_D4s_v5` | 1 | 2 |

POC sizing, not a production recommendation. All pools autoscale within these bounds; use start/stop when idle. User-pool scale-to-zero is a [deferred target design (#3)](https://github.com/flok-ai/infrastructure/issues/3). Scheduling labels and taints for workloads: see [workload integration](./docs/workload-integration.md#scheduling).

### Kubernetes resources

| Namespace | Runs | Terraform creates |
|---|---|---|
| `platform` | Platform-services app (workflow and artifact APIs) | ServiceAccount `platform-services`; caller authentication RBAC; SecretProviderClass `platform-services-secrets` |
| `argo` | Argo Workflows controller and server | ServiceAccounts `argo-workflow-controller`, `argo-server`; controller config Role |
| `github-broker` | GitHub token broker | ServiceAccount `token-broker` |
| `agents` | Agent workflow pods and the trusted `foreman` and `run-reporter` steps | ServiceAccounts `planner`, `coder`, `reviewer`, `open-pr`, `foreman`, `run-reporter`, `argo-executor`; Roles for the Argo controller, executor and platform-services; SecretProviderClasses `coder-secrets`, `planner-secrets`, `reviewer-secrets`, `foreman-secrets`, `run-reporter-secrets`; NetworkPolicy `deny-imds` |
| `kube-system` | — | ConfigMap `container-azm-ms-agentconfig` (container log filters) |

Agent pods run LLM-driven code, so `agents` has two extra controls:

- **Pod Security `baseline`, enforced.** Rejects `hostNetwork`, `privileged`, `hostPath`, host ports and capabilities beyond the container runtime defaults, so no Docker-in-Docker. `restricted` is warn/audit only: `kubectl apply` prints what templates would need for it.
- **NetworkPolicy `deny-imds`.** Allows all egress except `169.254.169.254`, so pods can't get tokens for node identities such as the kubelet's. Only IMDS is blocked: agents still reach every pod and the internet. Workload identity doesn't need IMDS: it uses the projected ServiceAccount token.

Argo itself is installed with Helm, not Terraform; see [deployment](./docs/deployment.md#install-argo-workflows).

## Identity and access model (IAM)

Workload identities only. The other identities are summarised [below](#other-identities). How workloads mount their secrets: [workload integration](./docs/workload-integration.md).

### Who can become which identity?

Each Azure-federated ServiceAccount is trusted by one managed identity through a federated identity credential (FIC). FIC subject = `system:serviceaccount:<ns>:<sa>`, issuer = the AKS OIDC issuer.

```
  KUBERNETES (ai-sdlc-cluster-rg)                     ENTRA ID (ai-sdlc-identities-rg)
  namespace / ServiceAccount                          user-assigned managed identity
  ─────────────────────────────────────────           ───────────────────────────────

  ┌─ platform ─────────────────────────────┐
  │  platform-services                     │ ══FIC══► platform-services-mi
  └────────────────────────────────────────┘
  ┌─ github-broker ────────────────────────┐
  │  token-broker                          │ ══FIC══► gh-token-broker-mi
  └────────────────────────────────────────┘
  ┌─ argo ─────────────────────────────────┐
  │  argo-workflow-controller              │ ── no Azure identity
  │  argo-server                           │ ── no Azure identity
  └────────────────────────────────────────┘
  ┌─ agents  (untrusted: PSS baseline, IMDS blocked) ┐
  │  foreman      (trusted bootstrap step) │ ══FIC══► foreman-mi       ┐ Gateway key only
  │  run-reporter (trusted exit handler)   │ ══FIC══► run-reporter-mi  ┘ (#79)
  │  planner                               │ ══FIC══► planner-mi       ┐ Secret reads only
  │  coder                                 │ ══FIC══► coder-mi         │ (#26, #46)
  │  reviewer                              │ ══FIC══► reviewer-mi      ┘
  │  open-pr                               │ ── no identity
  │  argo-executor                         │ ── no identity (ADR-003)
  └──────────────────────────────────────────────────┘
```

### Where does each grant land?

Grants are pinned to the level of the resource hierarchy they are scoped to. Nothing is granted at vault scope; storage grants are at container scope except the delegator role.

```
Legend   ◄── role ──   Azure RBAC role assignment (Terraform, modules/identities/_rbac.tf)
         ◄┄┄ SQL ┄┄┄   PostgreSQL role + GRANTs (manual, docs/deployment.md; not Azure RBAC)
         ·· none       resource exists, no workload identity can read it


KEY VAULT  ai-sdlc-{suffix}-kv                      ·· no workload grant at vault scope
│                                                     (only the deployer: Key Vault Administrator)
│
├─ secret  token-broker-gh-app-private-key◄── Secrets User ── gh-token-broker-mi
├─ secret  agent-gpg-private-key          ◄── Secrets User ── coder-mi
├─ secret  vercel-ai-gateway-api-key      ◄── Secrets User ── coder-mi, planner-mi, reviewer-mi,
│                                                             foreman-mi, run-reporter-mi
├─ secret  github-oauth-client-id         ◄── Secrets User ── platform-services-mi
├─ secret  github-oauth-client-secret     ◄── Secrets User ── platform-services-mi
├─ secret  session-password               ◄── Secrets User ── platform-services-mi
├─ secret  agent-gpg-public-key           ·· none
├─ secret  agent-gpg-fingerprint          ·· none
└─ secret  argo-executor-token            ·· none  (copied into a K8s Secret by hand)


STORAGE ACCOUNT  aisdlc{suffix}artifacts            ◄── Blob Delegator ── platform-services-mi, ai-sdlc-local-dev
│                                                     (signs user-delegation SAS; no blob
│                                                      access on its own)
├─ container  artifacts                   ◄── Blob Data Contributor ── platform-services-mi, ai-sdlc-local-dev
└─ container  local-dev                   ◄── Blob Data Contributor ── ai-sdlc-local-dev


POSTGRESQL  ai-sdlc-{suffix}-psql                   Entra-only auth; Entra admin = deployer
│                                                     (Azure RBAC grants no data access here)
│
└─ database  workflow                     ◄┄┄ SQL ┄┄┄ platform-services-mi
      DB: CONNECT, CREATE   schema public: USAGE, CREATE   (applied 2026-11-10, #31)
```

### Access matrix

One table per service. Rows are the narrowest scope a grant can land on; columns are the identities with any grant on that service. Empty = no access.

**Key Vault** — `Key Vault Secrets User`, one assignment per secret

| Secret | `gh-token-broker` | `platform-services` | `planner` | `coder` | `reviewer` | `foreman` | `run-reporter` |
|---|:---:|:---:|:---:|:---:|:---:|:---:|:---:|
| `token-broker-gh-app-private-key` | Read | | | | | | |
| `agent-gpg-private-key` | | | | Read | | | |
| `vercel-ai-gateway-api-key` | | | Read | Read | Read | Read | Read |
| `github-oauth-client-id` | | Read | | | | | |
| `github-oauth-client-secret` | | Read | | | | | |
| `session-password` | | Read | | | | | |
| `agent-gpg-public-key` | | | | | | | |
| `agent-gpg-fingerprint` | | | | | | | |
| `argo-executor-token` | | | | | | | |

**Blob Storage**

| Scope | `platform-services` | `ai-sdlc-local-dev` |
|---|:---:|:---:|
| `aisdlc{suffix}artifacts` account | Delegator¹ | Delegator¹ |
| └ `artifacts` container | Read/write | Read/write |
| └ `local-dev` container | | Read/write |

- Read/write = `Storage Blob Data Contributor`.
- ¹ `Storage Blob Delegator`: signs user-delegation SAS URLs. Grants no blob access by itself; a SAS can't exceed the container-scoped grant.

**PostgreSQL** — database roles granted with SQL, not Azure RBAC

| Database | `platform-services` |
|---|:---:|
| `workflow` | Read/write² |

- ² `CONNECT, CREATE` on the database and `USAGE, CREATE` on schema `public`; the app owns the tables it creates. Applied 2026-11-10 ([#31](https://github.com/flok-ai/infrastructure/issues/31)).

**Kubernetes API — caller authentication**

| ServiceAccount | Scope | Permission |
|---|---|---|
| `github-broker/token-broker` | Cluster | [`authentication.k8s.io/tokenreviews: create`](https://kubernetes.io/docs/reference/kubernetes-api/definitions/token-review-v1-authentication/) |
| `github-broker/token-broker` | `agents` namespace | `pods: get` |
| `platform/platform-services` | Cluster | [`authentication.k8s.io/tokenreviews: create`](https://kubernetes.io/docs/reference/kubernetes-api/definitions/token-review-v1-authentication/) |
| `platform/platform-services` | `agents` namespace | `pods: get` |

The broker's `github-broker-secrets` SecretProviderClass mounts only `token-broker-gh-app-private-key`, using its existing secret-scoped Key Vault grant. No secret values or Kubernetes Secret synchronization are managed by Terraform.

### Network reach

Applies to every pod, not per identity:

```
  any pod on AKS nodes ──service endpoint──► Key Vault, the artifacts storage account
  any pod on AKS nodes ──egress public IP──► PostgreSQL (firewall allowlist)
```

The network rules let every node reach these services. Only the identity grants above decide what a pod can actually read or write. Details: [Network access](#network-access).

### Other identities

| Identity | Federated to | Role → scope |
|---|---|---|
| `ai-sdlc-control-plane-mi` | AKS control plane | Managed Identity Operator → kubelet identity; Network Contributor → nodes subnet, egress IP |
| `ai-sdlc-kubelet-mi` | AKS nodes | AcrPull → registry |
| `ai-sdlc-agent-images-github-push-mi` | GitHub `flok-ai/agent-images`, `production` environment | AcrPush → registry |
| `ai-sdlc-platform-services-github-push-mi` | GitHub `flok-ai/platform-services`, `production` environment | AcrPush → registry |
| `ai-sdlc-github-broker-github-push-mi` | GitHub `flok-ai/github-broker`, `production` environment | AcrPush → registry |
| `platform-stop-github-mi` | GitHub `flok-ai/infrastructure`, `prod` environment | Azure Kubernetes Service Contributor Role → cluster; Contributor → PostgreSQL server |
| Key Vault CSI add-on identity | AKS-managed, on every node | None |

## Unverified

- For [#82](https://github.com/flok-ai/infrastructure/issues/82), verify that the existing production GitHub OIDC identities can lock an ACR tag, its manifest digest and its index children. After the publish steps are in place, confirm that a release locks all three, a push of a different image to the same version is rejected, and an eligible `sha-*` tag stays unlocked and appears in `make purge-acr-dry-run`. See [release lock verification](./docs/deployment.md#verify-release-locking-from-github-actions).
- For [#70](https://github.com/flok-ai/infrastructure/issues/70), check the retiring account is empty with `az storage blob list --account-name <argo-account> --container-name argo --auth-mode login`. With the cluster running, use the full `make plan` to review the retirement across modules. Expect three address moves for the retained artifacts resources, nine destroys for the retiring storage account, container, three grants, two federated credentials and two identities, and only the in-place client ID annotation removals on the two Argo ServiceAccounts. After applying, verify both ServiceAccounts still exist, the controller is running without restarts, and the Argo hello-world workflow succeeds.
- For [#63](https://github.com/flok-ai/infrastructure/issues/63), verify that platform-services still connects to `workflow` after the database cleanup.
- For the local-dev artifact grant, verify that `make plan-shared` adds the container-scoped role assignment. After applying, use `ai-sdlc-local-dev` from an allowed IP to upload, read, and delete a test blob in the `artifacts` container.
- For [#47](https://github.com/flok-ai/infrastructure/issues/47), run `make init-kv-secrets` before planning: the role assignments are scoped to the two `github-*` and one `session-password` secrets, which must exist. Verify that the plan then adds only the three `platform-services-mi` role assignments and the `platform-services-secrets` SecretProviderClass. The placeholder secrets come from the script and do not appear in the plan. After populating the secrets and applying, verify that a platform-services pod mounting the class sees three files, without printing their values.
- For [#60](https://github.com/flok-ai/infrastructure/issues/60), verify that the Terraform plan adds only the `agents/run-reporter` ServiceAccount. After applying, run `kubectl -n agents get sa run-reporter -o yaml` and confirm that `automountServiceAccountToken: false` is set and, until #79 is applied, the `azure.workload.identity/client-id` annotation is absent.
- For [#46](https://github.com/flok-ai/infrastructure/issues/46), verify the staged plans add only `reviewer-mi`, its federated credential, the gateway-key role assignment and `reviewer-secrets`. Expect an in-place client ID annotation on the existing `reviewer` ServiceAccount. After applying, verify that a reviewer test pod can read the mounted gateway-key file without printing its value.
- For [#79](https://github.com/flok-ai/infrastructure/issues/79), run the staged plans. `make plan-identities` should add only `foreman-mi`, `run-reporter-mi` and their two gateway-key role assignments. `make plan-cluster` should add only the `agents-foreman` and `agents-run-reporter` federated credentials. `make plan-k8s` should add only `foreman-secrets` and `run-reporter-secrets`, and update the `foreman` and `run-reporter` ServiceAccounts in place with the client ID annotation. `run-reporter` must keep `automountServiceAccountToken: false`, and the `deny-imds` NetworkPolicy must not change. After applying, check that a labeled test pod as each ServiceAccount mounts its class and sees only `vercel-ai-gateway-api-key`, without printing the value. Also check that it fails to mount `reviewer-secrets`.
- For [#74](https://github.com/flok-ai/infrastructure/issues/74), apply only after the broker's `0.3.0` image has been published by the new [publish workflow](https://github.com/flok-ai/github-broker/blob/main/.github/workflows/publish.yml). Review `make plan-identities` for exactly one role assignment destroyed (`github_broker_acr_import`) and no other changes. After applying, verify that the next broker release workflow run still pulls the SHA image and pushes the version tag.
- Review the [ADR-017 cleanup plans](./docs/deployment.md#retire-hmac-credentials-after-adr-017-cutover) and verify a full workflow run after applying the cleanup.
- After the platform stop schedule change reaches the default branch, verify that GitHub schedules a run for 20:17 in `Europe/Berlin`. Check actual start times in Actions for scheduling delays.
- Verify that applying the [temporary public access override](./docs/deployment.md#temporary-access-from-changing-ip-addresses) permits authorized Key Vault, Blob Storage, and PostgreSQL access from an unlisted IPv4 address. After applying the rollback, confirm that fresh connections from that address are blocked and existing allowlisted clients still work.
- Before applying [#44](https://github.com/flok-ai/infrastructure/issues/44), list the deployed federated credentials for all four identities with `az identity federated-credential list`. Check the platform stop value in particular: the previous Terraform default used `ref:refs/heads/main`, but both workflow jobs use the `prod` environment.
- Check that `make plan` shows only the four subject updates.
- After applying, rerun the three ACR publish workflows and manually dispatch the platform stop workflow to verify sign-in and execution.

Completed checks are in the [verification log](./docs/verification-log.md).

## License

[flok](https://github.com/flok-ai) infrastructure is licensed under the [GNU Affero General Public License v3.0 only](./LICENSE) (AGPL-3.0-only). Copies, modified versions and network deployments must keep the attribution described in [NOTICE](./NOTICE).

Versions up to and including v0.1.0 were released under the MIT License.
