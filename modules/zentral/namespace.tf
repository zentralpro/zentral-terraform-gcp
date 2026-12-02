#
# Namespace
#
# The namespace is the prefix of the resource names, like the name of the AWS zentral_ec2 module
# ("t-${tenant_namespace}" for the AWS SaaS tenants). ztl_admin gets it with --set-sd-namespace,
# like on AWS.
#
# With the default namespace, "ztl", every name is the historical one: "ztl-web-mig",
# "ztl-secret-engine", the "zentral_*" project metadata keys, … and nothing changes for the
# existing deployments. Some historical names do not start with "ztl-", so they are kept as they
# are. With another namespace, e.g. "t-a1b2c3":
#
# - resource names:          <namespace>-<name>, e.g. t-a1b2c3-web-mig
# - firewall rules:          <namespace>-allow-… (no prefix by default)
# - service accounts:        <namespace>-<role>, e.g. t-a1b2c3-monitoring
#                            (ztl-monitoring-service-account is already 30 characters, the maximum)
# - project metadata keys:   <namespace with _>_<key>, e.g. t_a1b2c3_fqdn (zentral_<key> by default)
# - KMS key rings:           <namespace>-<name>-<random>: key rings can never be deleted, so a
#                            re-created deployment must not reuse the name of the previous one
# - custom roles:            <namespace with _>_<random>_<Role>: a deleted role ID cannot be
#                            reused for 37 days
# - Cloud SQL:               <namespace>-master-<random>, like before
# - buckets:                 <namespace>-<usage>-<project>, unique across GCP like before
#
# and the resources that support labels get a "ztl-namespace" label, like the ZentralNamespace
# tag on AWS. The default deployment gets no label, to keep planning no changes.
#
# Vault is not namespaced: it is about to be removed, and a namespace cannot be set with a Vault
# instance (see the namespace variable). Only the always-created parts are namespaced: the
# *_vault_kms_unseal_* project metadata keys ("UNDEFINED", read by ztl_admin) and the
# allow-web-vault firewall rule of the vpc module.
#
# The certbot cloud function cannot be set with a namespace either (see the namespace variable):
# it writes the project metadata with a project-wide role, and needs the App Engine application of
# the project. It will be redone when the project metadata moves to a bucket.
#

locals {
  namespaced = var.namespace != "ztl"

  # prefix of the resource names
  prefix = var.namespace

  # prefix of the firewall rule names. The default rules have no prefix.
  firewall_prefix = local.namespaced ? "${var.namespace}-" : ""

  # namespace in the names that do not accept dashes
  namespace_underscored = replace(var.namespace, "-", "_")

  # prefix of the project metadata keys
  metadata_key_prefix = local.namespaced ? "${local.namespace_underscored}_" : "zentral_"

  # suffix of the names that cannot be reused after the resource is deleted
  unique_suffix = local.namespaced ? "-${random_id.namespace[0].hex}" : ""

  # prefix of the custom role IDs ([a-zA-Z0-9_.], 3 to 64 characters)
  custom_role_prefix = local.namespaced ? "${local.namespace_underscored}_${random_id.namespace[0].hex}_" : "ztl"

  # prefix of the display names and titles
  display_prefix = local.namespaced ? "Zentral ${var.namespace}" : "Zentral"

  # service account IDs (6 to 30 characters)
  service_account_ids = {
    for role in ["certbot", "clickhouse", "ek", "monitoring", "web", "worker"] :
    role => local.namespaced ? "${var.namespace}-${role}" : "ztl-${role}-service-account"
  }

  # labels, merged with the existing labels of a resource
  namespace_labels = local.namespaced ? { "ztl-namespace" = var.namespace } : {}

  # labels of the resources without other labels. null keeps the default resources unchanged.
  namespace_only_labels = local.namespaced ? local.namespace_labels : null

  # ztl_admin setup arguments, like on AWS. None by default: ztl_admin uses "ztl".
  ztl_admin_sd_args = local.namespaced ? " --set-sd-namespace ${var.namespace}" : ""
}

resource "random_id" "namespace" {
  count       = local.namespaced ? 1 : 0
  byte_length = 3
}
