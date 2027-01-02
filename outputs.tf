output "cluster" {
  description = "Cluster details available before the Kubernetes module is applied."
  value       = module.cluster.summary
}

output "summary" {
  value = {
    suffix     = local.suffix
    networking = module.networking
    shared     = module.shared
    identities = module.identities
    cluster    = module.cluster.summary
    kubernetes = module.kubernetes
  }
}

output "trusted_step_secret_provider_classes" {
  description = "SecretProviderClass names for the foreman and run-reporter workflow templates (#79)."
  value       = module.kubernetes.trusted_step_secret_provider_classes
}

output "platform_stop" {
  description = "Defaults for the Makefile start and stop targets; identifiers only, no credentials."
  value = {
    AKS_RESOURCE_GROUP         = module.cluster.summary.resource_group.name
    AKS_CLUSTER_NAME           = module.cluster.summary.aks_cluster.name
    AZ_POSTGRES_RESOURCE_GROUP = module.shared.resource_group.name
    AZ_POSTGRES_SERVER_NAME    = module.shared.postgres.name
  }
}

output "local_dev" {
  description = "Local-dev service principal identifiers; no credentials."
  value       = module.shared.local_dev
}
