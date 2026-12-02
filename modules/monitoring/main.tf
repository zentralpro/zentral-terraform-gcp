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
# With another namespace, they cover the resources of the namespaced deployment, the Pub/Sub
# subscriptions included: the zentral module creates them, named <namespace>-<Zentral subscription ID>.
locals {
  namespaced     = var.namespace != "ztl"
  display_prefix = local.namespaced ? "Zentral ${var.namespace}" : "Zentral"

  # Cloud SQL instance <namespace>-master-<suffix>. database_id is "<project>:<instance>".
  cloudsql_filter = local.namespaced ? " AND resource.label.database_id = starts_with(\"${data.google_client_config.current.project}:${var.namespace}-master-\")" : ""

  # instances with the ztl-namespace label
  vm_filter = local.namespaced ? " AND metadata.user_labels.\"ztl-namespace\" = \"${var.namespace}\"" : ""

  # <namespace>-raw-events-subscription, … and <namespace>-<store slug>-store-enriched-events-subscription.
  # The store slugs can contain dashes, so the store subscriptions of a namespace that starts with
  # this one and a dash (t-a1 and t-a1-x) also match. The SaaS namespaces, t-<6 hex characters>,
  # are never the start of another one.
  subscription_id_filter = local.namespaced ? "monitoring.regex.full_match(\"${var.namespace}-(raw-events|events|process-enriched-events|.+-store-enriched-events)-subscription\")" : "ends_with(\"-subscription\")"

  # exactly <namespace>-raw-events-topic, <namespace>-events-topic, <namespace>-enriched-events-topic,
  # not the topics of a namespace that starts with this one (t-a1 and t-a1-x)
  topic_id_filter = local.namespaced ? "monitoring.regex.full_match(\"${var.namespace}-(raw-|enriched-)?events-topic\")" : "has_substring(\"events\")"
}
