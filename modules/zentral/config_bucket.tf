#
# Config bucket
#
# The configuration ztl_admin reads, in a GCS bucket, like the S3 config bucket of the AWS
# zentral_ec2 module: same variables (config_bucket_name, config_bucket_prefix), same objects, same
# ztl_admin flags (--set-sd-config-bucket, --set-sd-config-bucket-prefix). Not with the certbot
# cloud function, which only knows the project metadata.
#
# It replaces the project metadata, which every VM of the project can read without any IAM check.
# Only the service accounts of the deployment can read the objects under its prefix.
#
# Objects, under the prefix:
#
# - parameters.json            Terraform: the small values, and what Terraform knows about the
#                              deployment (Cloud SQL, Redis, buckets, addresses, topics, …), so
#                              that ztl_admin does not need to list the project resources
# - base.json                  Terraform
# - ident_gateway_config.json  Terraform, when set
# - tls_cert, tls_chain        Terraform, when set
# - tls_cachain, mdm_cachain   Terraform, when set
# - igw_ra_cert                Terraform, with the IDent Gateway
# - auto_cachain               not written here, by the CA when there is one
# - locks/                     write-once lock objects (ifGenerationMatch=0), created by the
#                              instances, for the secrets ztl_admin writes:
#                              locks/<secret id>/<n>.lock. Nobody can delete them but the owners:
#                              a lifecycle rule deletes the *.lock objects after a day. A bucket
#                              given with config_bucket_name needs the same rule.
#
# One object per value that can be large, rather than one JSON document, like on AWS. ztl_admin
# reads parameters.json as one consistent snapshot.
#
# With a namespace, the config bucket is mandatory. Without one, it is enabled with
# config_bucket_enabled. With config_bucket_name, an existing bucket is used, e.g. one bucket per
# GCP project ("cell") with a prefix per deployment, like the AWS SaaS. It needs uniform
# bucket-level access for the IAM conditions, versioning, and a config_bucket_prefix.
#

locals {
  config_bucket_enabled = local.namespaced || var.config_bucket_enabled

  # number of the project metadata items
  project_metadata_count = local.config_bucket_enabled ? 0 : 1

  create_config_bucket = local.config_bucket_enabled && var.config_bucket_name == ""

  config_bucket_name = (
    !local.config_bucket_enabled ? null
    : local.create_config_bucket ? google_storage_bucket.config[0].name
    : var.config_bucket_name
  )

  # IAM condition resource names
  config_bucket_objects_resource_name = "projects/_/buckets/${coalesce(local.config_bucket_name, "-")}/objects/${var.config_bucket_prefix}"

  # the instance service accounts. They read the configuration, and create the lock objects.
  config_bucket_instance_service_accounts = merge(
    {
      monitoring = google_service_account.monitoring.email
      web        = google_service_account.web.email
      worker     = google_service_account.worker.email
    },
    var.clickhouse_instance_count > 0 ? { clickhouse = google_service_account.clickhouse[0].email } : {}
  )

  config_bucket_readers = local.config_bucket_enabled ? local.config_bucket_instance_service_accounts : {}

  config_bucket_lock_creators = local.config_bucket_enabled ? local.config_bucket_instance_service_accounts : {}

  # "1", 1, true, …
  distribute_tls_server_certs = contains(["1", "true"], lower(tostring(var.distribute_tls_server_certs)))
}

#
# Bucket
#

resource "google_storage_bucket" "config" {
  count = local.create_config_bucket ? 1 : 0

  name = "${local.prefix}-config-${data.google_client_config.current.project}"
  labels = merge({
    usage = "config"
  }, local.namespace_labels)
  location                    = data.google_client_config.current.region
  storage_class               = "REGIONAL"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = var.destroy_all_resources

  versioning {
    enabled = true
  }

  # the lock objects, only needed for the few seconds of the first write of a secret. Deleted, then
  # the deleted version, a day later, since the bucket is versioned.
  lifecycle_rule {
    condition {
      age            = 1
      matches_suffix = [".lock"]
      with_state     = "ANY"
    }
    action {
      type = "Delete"
    }
  }

  # keep the last 10 versions of each object
  lifecycle_rule {
    condition {
      num_newer_versions = 10
      with_state         = "ARCHIVED"
    }
    action {
      type = "Delete"
    }
  }
}

#
# IAM
#

# read access to the objects of the deployment
resource "google_storage_bucket_iam_member" "config_reader" {
  for_each = local.config_bucket_readers

  bucket = local.config_bucket_name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${each.value}"

  # objects under the prefix only. ztl_admin reads the objects by name, it does not list them:
  # with this condition, listing the bucket is denied.
  dynamic "condition" {
    for_each = var.config_bucket_prefix == "" ? [] : [1]
    content {
      title      = "${local.prefix}-config-read"
      expression = "resource.name.startsWith(\"${local.config_bucket_objects_resource_name}\")"
    }
  }
}

# create access to the lock objects, for the secrets that ztl_admin writes. Creating, not
# overwriting nor deleting: a lock is taken with ifGenerationMatch=0, and only once.
resource "google_storage_bucket_iam_member" "config_lock_creator" {
  for_each = local.config_bucket_lock_creators

  bucket = local.config_bucket_name
  role   = "roles/storage.objectCreator"
  member = "serviceAccount:${each.value}"

  condition {
    title      = "${local.prefix}-config-locks"
    expression = "resource.name.startsWith(\"${local.config_bucket_objects_resource_name}locks/\")"
  }
}

#
# Objects
#

data "google_compute_zones" "config" {
  count  = local.config_bucket_enabled ? 1 : 0
  region = data.google_client_config.current.region
}

resource "google_storage_bucket_object" "parameters_json" {
  count = local.config_bucket_enabled ? 1 : 0

  bucket       = local.config_bucket_name
  name         = "${var.config_bucket_prefix}parameters.json"
  content_type = "application/json"
  # lb_type only with the ALB: ztl_admin defaults to the NLB, and the parameters of the NLB
  # deployments do not change. password_reset_pubsub_topic only when set, for the same reason.
  content = jsonencode(merge({
    # configuration
    admin_email                    = var.admin_email
    admin_username                 = var.admin_username
    fqdn                           = var.fqdn
    fqdn_mtls                      = var.fqdn_mtls
    distribute_tls_server_certs    = local.distribute_tls_server_certs
    nginx_http_realip              = jsondecode(local.nginx_http_realip)
    origin_pull_ca_pem             = local.nginx_origin_pull_ca_pem
    collect_nginx_access_log       = var.collect_nginx_access_log
    geolite2_account_id            = var.geolite2_account_id
    ek_instance_count              = 0
    default_from_email             = var.default_from_email
    smtp_relay_host                = var.smtp_relay_host
    smtp_relay_user                = var.smtp_relay_user
    smtp_allowed_recipient_domains = var.smtp_allowed_recipient_domains
    crowdstrike_deb                = var.crowdstrike_deb
    xagt_deb                       = length(google_storage_bucket_object.xagt_deb) > 0 ? google_storage_bucket_object.xagt_deb[0].name : null
    xagt_config                    = length(google_storage_bucket_object.xagt_config) > 0 ? google_storage_bucket_object.xagt_config[0].name : null
    nessus_deb                     = length(google_storage_bucket_object.nessus_deb) > 0 ? google_storage_bucket_object.nessus_deb[0].name : null
    nessus_groups                  = var.nessus_groups
    secret_engine_kms_key_ring     = google_kms_key_ring.secret_engine.name
    secret_engine_kms_crypto_key   = google_kms_crypto_key.secret_engine.name

    # service discovery
    namespace                      = var.namespace
    region                         = data.google_client_config.current.region
    region_zones                   = sort(data.google_compute_zones.config[0].names)
    db_connection_name             = google_sql_database_instance.zentral.connection_name
    redis_host                     = google_redis_instance.cache.host
    zentral_bucket                 = google_storage_bucket.zentral.name
    dist_bucket                    = google_storage_bucket.dist.name
    monitoring_instance_private_ip = one(google_compute_address.monitoring[*].address)
    clickhouse_instance_private_ip = one(google_compute_address.clickhouse[*].address)
    raw_events_topic               = google_pubsub_topic.raw_events.id
    events_topic                   = google_pubsub_topic.events.id
    enriched_events_topic          = google_pubsub_topic.enriched_events.id
    # namespaced deployments: the prefix and the tags of the subscriptions Zentral creates
    pubsub_subscription_id_prefix = local.namespaced ? "${local.prefix}-" : null
    pubsub_subscription_tags      = local.pubsub_subscription_tags
    },
    local.alb ? { lb_type = var.lb_type } : {},
    var.password_reset_pubsub_topic == null ? {} : { password_reset_pubsub_topic = var.password_reset_pubsub_topic },
  ))
}

resource "google_storage_bucket_object" "base_json" {
  count = local.config_bucket_enabled ? 1 : 0

  bucket       = local.config_bucket_name
  name         = "${var.config_bucket_prefix}base.json"
  content_type = "application/json"
  content      = var.base_json
}

resource "google_storage_bucket_object" "ident_gateway_config_json" {
  count = local.config_bucket_enabled && local.configure_igw ? 1 : 0

  bucket       = local.config_bucket_name
  name         = "${var.config_bucket_prefix}ident_gateway_config.json"
  content_type = "application/json"
  content      = var.ident_gateway_config_json
}

resource "google_storage_bucket_object" "igw_ra_cert" {
  count = local.config_bucket_enabled && local.configure_igw ? 1 : 0

  bucket  = local.config_bucket_name
  name    = "${var.config_bucket_prefix}igw_ra_cert"
  content = tls_self_signed_cert.igw_ra[0].cert_pem
}

resource "google_storage_bucket_object" "tls_cachain" {
  count = local.config_bucket_enabled && var.tls_cachain != "UNDEFINED" ? 1 : 0

  bucket  = local.config_bucket_name
  name    = "${var.config_bucket_prefix}tls_cachain"
  content = var.tls_cachain
}

resource "google_storage_bucket_object" "mdm_cachain" {
  count = local.config_bucket_enabled && var.mdm_cachain != "UNDEFINED" ? 1 : 0

  bucket  = local.config_bucket_name
  name    = "${var.config_bucket_prefix}mdm_cachain"
  content = var.mdm_cachain
}

resource "google_storage_bucket_object" "tls_cert" {
  count = local.config_bucket_enabled && var.tls_cert != "UNDEFINED" ? 1 : 0

  bucket  = local.config_bucket_name
  name    = "${var.config_bucket_prefix}tls_cert"
  content = var.tls_cert
}

resource "google_storage_bucket_object" "tls_chain" {
  count = local.config_bucket_enabled && var.tls_chain != "UNDEFINED" ? 1 : 0

  bucket  = local.config_bucket_name
  name    = "${var.config_bucket_prefix}tls_chain"
  content = var.tls_chain
}
