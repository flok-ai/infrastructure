# Workload integration

What workloads maintained in other repos (workflow templates, platform-services, agent images) must do to use the identities, ServiceAccounts and secret mounts this repo creates. For who can read what, see the [identity diagrams in the README](../README.md#identity-and-access-model-iam).

Key Vault values were populated under #21. Don't rerun initialization or reset for these changes. Terraform only configures names, grants and CSI references.

## Scheduling

- Platform services select `kubernetes.azure.com/agentpool: platform`.
- Agent pods select `kubernetes.azure.com/agentpool: agents` and tolerate `workload=agents:NoSchedule`.
- These settings don't isolate anything for security.

## Trusted foreman step (ADR-017)

- Run the bootstrap step as `foreman` in `agents`. It uses a projected ServiceAccount token with audience `platform-services` to register the run.
- The ServiceAccount has no Kubernetes Secret-create grant. Its only Azure access is the gateway-key read below (#79).

## Trusted step gateway-key mounts (#79)

| ServiceAccount / identity | SecretProviderClass | Mounted file names |
|---|---|---|
| `foreman` / `foreman-mi` | `foreman-secrets` | `vercel-ai-gateway-api-key` |
| `run-reporter` / `run-reporter-mi` | `run-reporter-secrets` | `vercel-ai-gateway-api-key` |

- Root `trusted_step_secret_provider_class_names` selects the steps and class names. The root output `trusted_step_secret_provider_classes` returns the names.
- Both steps call the cheapest model tier once per run to write a TL;DR: the foreman for the issue ([workflows#52](https://github.com/flok-ai/workflows/issues/52)), the run reporter for the pull request ([workflows#55](https://github.com/flok-ai/workflows/issues/55)). Decision: [platform-services#116](https://github.com/flok-ai/platform-services/issues/116).
- Wire them like the agent mounts below: pod label `azure.workload.identity/use: "true"`, pod annotation `azure.workload.identity/skip-containers: "init;wait"`, and a read-only CSI volume with the class from the table. `run-reporter` keeps `automountServiceAccountToken: false`; the CSI mount doesn't need the automounted token, as the planner mount shows.

## Agent secret mounts (#18, #26, #38, #46)

| ServiceAccount / identity | SecretProviderClass | Mounted file names |
|---|---|---|
| `coder` / `coder-mi` | `coder-secrets` | `agent-gpg-private-key`, `vercel-ai-gateway-api-key` |
| `planner` / `planner-mi` | `planner-secrets` | `vercel-ai-gateway-api-key` |
| `reviewer` / `reviewer-mi` | `reviewer-secrets` | `vercel-ai-gateway-api-key` |

- Root `agent_secret_provider_class_names` selects the roles and their class names; `key_vault_secret_names` supplies object/file names.
- In the workflows repo, set `serviceAccountName` to the role, label the pod `azure.workload.identity/use: "true"` and annotate it with `azure.workload.identity/skip-containers: "init;wait"`. Without the annotation, the webhook adds the projected token volume to every container, including Argo's `init` and `wait` ([pod annotations](https://azure.github.io/azure-workload-identity/docs/topics/service-account-labels-and-annotations.html#pod)). Add a read-only CSI volume using the matching class and mount it in the main container only. Use the ServiceAccount and class from the table for each role.

```yaml
# Pod metadata:
metadata:
  labels:
    azure.workload.identity/use: "true"
  annotations:
    azure.workload.identity/skip-containers: "init;wait"
# Pod spec fragment:
spec:
  serviceAccountName: coder
  automountServiceAccountToken: false
  volumes:
    - name: agent-secrets
      csi:
        driver: secrets-store.csi.k8s.io
        readOnly: true
        volumeAttributes:
          secretProviderClass: coder-secrets
  # Add to the existing main container's volumeMounts only:
  # - name: agent-secrets
  #   mountPath: /mnt/agent-secrets
  #   readOnly: true
```

- Files appear under `/mnt/agent-secrets/<object-name>`. The agent entrypoint maps the gateway key to `AI_GATEWAY_API_KEY`; coder imports the private key into its private GPG home. Do not print values or pass them through Argo parameters. No Kubernetes Secret synchronization is configured.
- No GitHub credential is mounted. The shared PAT was retired in [#38](https://github.com/flok-ai/infrastructure/issues/38); the workflow gets short-lived GitHub tokens from the broker.
- CSI uses workload identity; the node CSI add-on identity gets no grant.

> [!IMPORTANT]
> **ADR discrepancy:** [ADR-003](https://github.com/flok-ai/flok/blob/main/architecture/decisions/003-platform-services-vs-agent-pods.md) lists planner and coder as the initial release’s Key Vault readers. [#46](https://github.com/flok-ai/infrastructure/issues/46) extends the same secret-scoped pattern to reviewer. The reviewer workflow wiring is tracked in [workflows#20](https://github.com/flok-ai/workflows/issues/20).

## Platform services (ADR-017)

- Run as ServiceAccount `platform-services` in `platform`. Azure workload identity still provides access to Blob Storage and PostgreSQL.
- The ServiceAccount can create [TokenReview](https://kubernetes.io/docs/reference/kubernetes-api/definitions/token-review-v1-authentication/) requests and get pods in `agents` to verify the caller. The Deployment lives in [platform-services](https://github.com/flok-ai/platform-services/issues/69).

## Platform-services sign-in secrets (#47)

- SecretProviderClass `platform-services-secrets` in `platform` (root variable `platform_services_secret_provider_class_name`) mounts `github-oauth-client-id`, `github-oauth-client-secret` and `session-password` as files named after the secrets. It uses the existing `platform-services-mi`, with a `Key Vault Secrets User` grant on each secret.
- The Deployment must set the workload-identity pod label and mount the CSI volume read-only at `/mnt/secrets`. The [platform-services entrypoint](https://github.com/flok-ai/platform-services/blob/main/server/entrypoint.sh) must read the three filenames above when exporting `NUXT_OAUTH_GITHUB_CLIENT_ID`, `NUXT_OAUTH_GITHUB_CLIENT_SECRET` and `NUXT_APP_SECRET`. No Kubernetes Secret synchronization is configured.

## GitHub token broker

- Runs as ServiceAccount `token-broker` in `github-broker`, annotated for `gh-token-broker-mi`.
- SecretProviderClass `github-broker-secrets` (root variable `github_broker_secret_provider_class_name`) mounts the single file `token-broker-gh-app-private-key`. The broker Deployment must set the workload-identity pod label and mount this CSI volume read-only; no Kubernetes Secret synchronization is configured.
- Its Kubernetes API token needs permission to create [TokenReview](https://kubernetes.io/docs/reference/kubernetes-api/definitions/token-review-v1-authentication/) requests and get pods in `agents`; Terraform grants only those two permissions. The Deployment and Service remain in the broker repository.
- Its repository's `production` GitHub environment uses the client ID from `github_workflows.github_broker.client_id` for OIDC image pushes. The federated subject is `repo:flok-ai@359029669/github-broker@1433193704:environment:production`; matching the emitted subject and a successful push remain unverified until the human-run workflow.
