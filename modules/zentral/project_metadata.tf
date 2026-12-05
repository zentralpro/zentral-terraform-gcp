#
# Project metadata
#
# The configuration of the deployments without a config bucket (see config_bucket.tf). Every VM
# of the project can read the project metadata, so a namespaced deployment, which shares its
# project, never writes it.
#

resource "google_compute_project_metadata_item" "admin_email" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}admin_email"
  value = var.admin_email
}

resource "google_compute_project_metadata_item" "admin_username" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}admin_username"
  value = var.admin_username
}

resource "google_compute_project_metadata_item" "base_json" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}base_json"
  value = var.base_json
}

resource "google_compute_project_metadata_item" "fqdn" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}fqdn"
  value = var.fqdn
}

resource "google_compute_project_metadata_item" "fqdn_mtls" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}fqdn_mtls"
  value = var.fqdn_mtls
}

resource "google_compute_project_metadata_item" "tls_cert" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}tls_cert"
  value = var.tls_cert

  # not managed by tf
  lifecycle {
    ignore_changes = [
      value
    ]
  }
}

resource "google_compute_project_metadata_item" "tls_chain" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}tls_chain"
  value = var.tls_chain

  # not managed by tf
  lifecycle {
    ignore_changes = [
      value
    ]
  }
}

resource "google_compute_project_metadata_item" "auto_cachain" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}auto_cachain"
  value = "UNDEFINED"

  # not managed by tf
  lifecycle {
    ignore_changes = [
      value
    ]
  }
}

resource "google_compute_project_metadata_item" "tls_cachain" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}tls_cachain"
  value = var.tls_cachain
}

resource "google_compute_project_metadata_item" "mdm_cachain" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}mdm_cachain"
  value = var.mdm_cachain
}

resource "google_compute_project_metadata_item" "distribute_tls_server_certs" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}distribute_tls_server_certs"
  value = var.distribute_tls_server_certs
}

resource "google_compute_project_metadata_item" "nginx_http_realip" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}nginx_http_realip"
  value = local.nginx_http_realip
}

# The load balancer type, like the lb_type parameter on AWS. Only with the ALB: ztl_admin defaults
# to the NLB, and the NLB deployments plan no changes.
resource "google_compute_project_metadata_item" "lb_type" {
  count = local.alb ? local.project_metadata_count : 0

  key   = "${local.metadata_key_prefix}lb_type"
  value = var.lb_type
}

# The password reset topic, like the password_reset_sqs_queue_arn parameter on AWS. Only when set:
# the other deployments plan no changes.
resource "google_compute_project_metadata_item" "password_reset_pubsub_topic" {
  count = var.password_reset_pubsub_topic == null ? 0 : local.project_metadata_count

  key   = "${local.metadata_key_prefix}password_reset_pubsub_topic"
  value = var.password_reset_pubsub_topic
}

resource "google_compute_project_metadata_item" "origin_pull_ca_pem" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}origin_pull_ca_pem"
  value = local.nginx_origin_pull_ca_pem
}

resource "google_compute_project_metadata_item" "collect_nginx_access_log" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}collect_nginx_access_log"
  value = var.collect_nginx_access_log ? "1" : "0"
}

resource "google_compute_project_metadata_item" "geolite2_account_id" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}geolite2_account_id"
  value = var.geolite2_account_id
}

# The ek instance is no longer managed here, but ztl_admin still requires this key.
resource "google_compute_project_metadata_item" "ek_instance_count" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}ek_instance_count"
  value = "0"
}

# VmDnsSetting is a project setting, for the deployment that owns the project. A namespaced
# deployment shares the project and must not set it: two deployments cannot manage the same key.
resource "google_compute_project_metadata_item" "vm_dns_setting" {
  count = local.namespaced ? 0 : 1

  key   = "VmDnsSetting"
  value = "ZonalPreferred"
}

resource "google_compute_project_metadata_item" "default_from_email" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}default_from_email"
  value = var.default_from_email
}

resource "google_compute_project_metadata_item" "smtp_relay_host" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}smtp_relay_host"
  value = var.smtp_relay_host
}

resource "google_compute_project_metadata_item" "smtp_relay_user" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}smtp_relay_user"
  value = var.smtp_relay_user
}

resource "google_compute_project_metadata_item" "smtp_allowed_recipient_domains" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}smtp_allowed_recipient_domains"
  value = jsonencode(var.smtp_allowed_recipient_domains)
}

resource "google_compute_project_metadata_item" "crowdstrike_deb" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}crowdstrike_deb"
  value = var.crowdstrike_deb
}

resource "google_compute_project_metadata_item" "xagt_deb" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}xagt_deb"
  value = length(google_storage_bucket_object.xagt_deb) > 0 ? google_storage_bucket_object.xagt_deb[0].name : "UNDEFINED"
}

resource "google_compute_project_metadata_item" "xagt_config" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}xagt_config"
  value = length(google_storage_bucket_object.xagt_config) > 0 ? google_storage_bucket_object.xagt_config[0].name : "UNDEFINED"
}

resource "google_compute_project_metadata_item" "nessus_deb" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}nessus_deb"
  value = length(google_storage_bucket_object.nessus_deb) > 0 ? google_storage_bucket_object.nessus_deb[0].name : "UNDEFINED"
}

resource "google_compute_project_metadata_item" "nessus_groups" {
  count = local.project_metadata_count

  key   = "${local.metadata_key_prefix}nessus_groups"
  value = var.nessus_groups
}
