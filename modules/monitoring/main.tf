terraform {
  required_version = ">= 1.11"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.0"
    }
  }
}

data "google_client_config" "current" {}

# With the default namespace, "ztl", the alerts cover the whole project, as before.
# With another namespace, they cover the resources of the namespaced deployment, except the Pub/Sub
# subscriptions: Zentral does not namespace their names (raw-events-subscription, …), so the
# subscription alerts still cover the whole project.
locals {
  namespaced     = var.namespace != "ztl"
  display_prefix = local.namespaced ? "Zentral ${var.namespace}" : "Zentral"

  # Cloud SQL instance <namespace>-master-<suffix>. database_id is "<project>:<instance>".
  cloudsql_filter = local.namespaced ? " AND resource.label.database_id = starts_with(\"${data.google_client_config.current.project}:${var.namespace}-master-\")" : ""

  # instances with the ztl-namespace label
  vm_filter = local.namespaced ? " AND metadata.user_labels.\"ztl-namespace\" = \"${var.namespace}\"" : ""

  # exactly <namespace>-raw-events-topic, <namespace>-events-topic, <namespace>-enriched-events-topic,
  # not the topics of a namespace that starts with this one (t-a1 and t-a1-x)
  topic_id_filter = local.namespaced ? "monitoring.regex.full_match(\"${var.namespace}-(raw-|enriched-)?events-topic\")" : "has_substring(\"events\")"
}
