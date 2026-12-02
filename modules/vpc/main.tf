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

# With the default namespace, "ztl", the historical names: the "zentral" network, "ztl-nat-router",
# "allow-iap-ssh", … With another namespace, e.g. "t-a1b2c3": "t-a1b2c3-network",
# "t-a1b2c3-nat-router", "t-a1b2c3-allow-iap-ssh", …
locals {
  namespaced      = var.namespace != "ztl"
  prefix          = var.namespace
  firewall_prefix = local.namespaced ? "${var.namespace}-" : ""
  network_name    = local.namespaced ? "${var.namespace}-network" : "zentral"
  # labels of the resources without other labels. null keeps the default resources unchanged.
  namespace_only_labels = local.namespaced ? { "ztl-namespace" = var.namespace } : null
}
