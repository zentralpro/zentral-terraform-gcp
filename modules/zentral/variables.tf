# vpc network id
variable "network_id" {
  type = string
}

# vpc subnetwork name
variable "subnetwork_name" {
  type = string
}

# external admins
variable "external_admins" {
  type    = list(string)
  default = []

  # Their roles are project-wide (set the metadata of any instance, see all the instances, open
  # an IAP tunnel to any instance): in a project shared by namespaced deployments, they would
  # have access to all of them. Give the operators access at the project level instead.
  validation {
    condition     = var.namespace == "ztl" || length(var.external_admins) == 0
    error_message = "A namespaced deployment cannot have external admins: their roles are project-wide."
  }
}

# web instances managed instance group target size
variable "web_mig_target_size" {
  default = 2
}

variable "web_mig_distribution_policy_zones" {
  description = "Zones to use to distribute the web instances"
  type        = list(string)
  default     = null
}

# worker instances managed instance group target size
variable "worker_mig_target_size" {
  default = 1
}

variable "worker_mig_distribution_policy_zones" {
  description = "Zones to use to distribute the worker instances"
  type        = list(string)
  default     = null
}

# project metadata used during setup

variable "admin_email" {
  type = string
}

variable "admin_username" {
  type = string
}

variable "fqdn" {
  type = string
}

variable "fqdn_mtls" {
  default = "UNDEFINED"
}

variable "tls_cert" {
  default = "UNDEFINED"
}

variable "tls_chain" {
  default = "UNDEFINED"
}

variable "tls_privkey" {
  default = "UNDEFINED"
}

variable "tls_cachain" {
  default = "UNDEFINED"
}

variable "mdm_cachain" {
  default = "UNDEFINED"
}

variable "distribute_tls_server_certs" {
  default = "0"
}

# http://nginx.org/en/docs/http/ngx_http_realip_module.html
variable "set_real_ip_from" {
  description = "Nginx realip module. List of trusted addresses that are known to send correct replacement addresses."
  type        = list(string)
  default     = []
}

# http://nginx.org/en/docs/http/ngx_http_realip_module.html
variable "real_ip_header" {
  description = "Nginx realip module. Request header field whose value will be used to replace the client address."
  default     = "UNDEFINED"
}

variable "origin_pull_ca_pem" {
  description = "PEM CA file that can be used to authenticate origin for the non-mTLS server (like Cloudflare)"
  default     = "UNDEFINED"
}

variable "collect_nginx_access_log" {
  description = "Boolean to activate or deactivate the collection of the Nginx access log."
  default     = true
}

variable "geolite2_account_id" {
  default = "UNDEFINED"
}

variable "geolite2_license_key" {
  default = "UNDEFINED"
}

variable "base_json" {
  description = "The base.json skeleton"
  type        = string
}

variable "ident_gateway_config_json" {
  description = "Configuration for the IDent Gateway"
  type        = string
  default     = "UNDEFINED"
}

# splunk

variable "splunk_hec_token" {
  default = "UNDEFINED"
}

variable "splunk_api_token" {
  default = "UNDEFINED"
}

variable "splunk_api_cf_access_client_secret" {
  default = "UNDEFINED"
}

# instances

variable "images_project" {
  description = "The ID of the project from which the images are distributed"
  default     = "sublime-delight-encoder"
}

variable "web_image" {
  default = "LATEST"
}

variable "web_image_id" {
  default = "LATEST"
}

variable "web_machine_type" {
  default = "t2d-standard-1"
}

variable "web_instance_disk_size" {
  default = 20
}

variable "worker_image" {
  default = "LATEST"
}

variable "worker_image_id" {
  default = "LATEST"
}

variable "worker_machine_type" {
  default = "t2d-standard-1"
}

variable "worker_instance_disk_size" {
  default = 20
}

variable "db_tier" {
  default = "db-custom-1-3840"
}

variable "db_version" {
  default = "POSTGRES_15"
}

variable "db_max_connections" {
  description = <<EOT
PostgreSQL max_connections flag. null keeps the Cloud SQL default, which depends on the tier (100 for db-custom-1-3840).
Each web instance holds up to 4 connections per gunicorn worker, and a rolling update runs up to web_mig_target_size + 3 web instances.
Changing this value restarts the Cloud SQL instance.
EOT
  type        = number
  default     = null
  validation {
    condition     = var.db_max_connections == null || (var.db_max_connections >= 14 && var.db_max_connections <= 262143)
    error_message = "max_connections must be between 14 and 262143 (Cloud SQL range)."
  }
}

variable "monitoring_image" {
  default = "LATEST"
}

variable "monitoring_image_id" {
  default = "LATEST"
}

variable "monitoring_machine_type" {
  default = "t2d-standard-1"
}

variable "monitoring_instance_disk_size" {
  default = 20
}

variable "monitoring_prometheus_data_disk_snapshot" {
  description = "Snapshot to create the Prometheus data disk from, for example when moving the monitoring instance to a Hyperdisk machine series (N4A, C4A, …). Only used when the disk is created."
  type        = string
  default     = null
}

variable "monitoring_grafana_data_disk_snapshot" {
  description = "Snapshot to create the Grafana data disk from, for example when moving the monitoring instance to a Hyperdisk machine series (N4A, C4A, …). Only used when the disk is created."
  type        = string
  default     = null
}

# ClickHouse

variable "clickhouse_instance_count" {
  description = "Number of ClickHouse instances, 0 or 1. The ClickHouse store must also be provisioned in base.json."
  type        = number
  default     = 0
  validation {
    condition     = var.clickhouse_instance_count >= 0 && var.clickhouse_instance_count <= 1
    error_message = "The number of ClickHouse instances must be 0 or 1."
  }
}

variable "clickhouse_image" {
  default = "LATEST"
}

variable "clickhouse_image_id" {
  default = "LATEST"
}

variable "clickhouse_machine_type" {
  description = "ClickHouse machine type. Only arm64 images are built for ClickHouse."
  type        = string
  default     = "n4a-standard-1"
  validation {
    condition     = can(regex("^(t2a|c4a|n4a)-", var.clickhouse_machine_type))
    error_message = "The ClickHouse images are only built for arm64: use a t2a, c4a or n4a machine type."
  }
}

variable "clickhouse_instance_disk_size" {
  description = "Size in GB of the ClickHouse boot disk"
  type        = number
  default     = 20
}

variable "clickhouse_data_disk_size" {
  description = "Size in GB of the ClickHouse data disk"
  type        = number
  default     = 100
}

# DB backup

variable "db_backup_enabled" {
  default = false
}

variable "db_backup_start_time" {
  default     = "00:00"
  description = "Beginning (24-hour time, UTC) of a 4-hour backup window"
}

variable "db_backup_count" {
  default = 7
}

variable "db_point_in_time_recovery_enabled" {
  default = false
}

variable "db_transaction_log_retention_days" {
  default = 7
}

# smtp

variable "default_from_email" {
  default = "UNDEFINED"
}

variable "smtp_relay_host" {
  default = "UNDEFINED"
}

variable "smtp_relay_user" {
  default = "UNDEFINED"
}

variable "smtp_relay_password" {
  default = "UNDEFINED"
}

variable "smtp_allowed_recipient_domains" {
  default = []
  type    = list(string)
}

# CrowdStrike

variable "crowdstrike_cid" {
  description = "CrowdStrike Customer ID Checksum for the Falcon Agent"
  default     = "UNDEFINED"
}

variable "crowdstrike_deb" {
  description = "Filename (Key) of the CrowdStrike Falcon Agent deb installer package on the dist bucket"
  default     = "UNDEFINED"
}

# FireEye xagt

variable "xagt_deb_file" {
  description = "Path to the FireEye xagt Debian package"
  default     = "UNDEFINED"
}

variable "xagt_config_file" {
  description = "Path to the FireEye xagt config file"
  default     = "UNDEFINED"
}

# Tenable Nessus

variable "nessus_deb_file" {
  description = "Path to the Tenable Nessus Debian package"
  default     = "UNDEFINED"
}

variable "nessus_key" {
  description = "Tenable Nessus key"
  default     = "UNDEFINED"
}

variable "nessus_groups" {
  description = "Tenable Nessus groups"
  default     = "UNDEFINED"
}

# Certbot cloud function

variable "cloudflare_api_token" {
  description = "Cloudflare API token"
  default     = "UNDEFINED"
}

variable "certbot_cloud_function" {
  description = "Enable certbot cloud function"
  default     = false
}

variable "certbot_source_archive_bucket" {
  description = "Name of the GCS bucket where the certbot cloud function source archive is published"
  default     = "zentral-pro-services-artifacts"
}

variable "certbot_source_archive_object" {
  description = "Path to the certbot cloud function source archive in the GCS bucket"
  default     = "ztl_admin/certbot_cloud_function/certbot_cloud_function-v0.1.148.zip"
}

# DANGER - ONLY FOR TESTS!!!
variable "destroy_all_resources" {
  description = "Set to true during testing to remove the db deletion protection and allow non-empty bucket deletion"
  default     = false
}

variable "namespace" {
  description = <<EOT
Namespace of the deployment: the prefix of the resource names, like the name of the AWS zentral_ec2
module. "t-<tenant namespace>" for the SaaS tenants, to run several of them in the same GCP project.
The default, "ztl", keeps the historical names. 3 to 11 lowercase letters, digits or dashes,
starting with a letter, so that all the names fit: at least 3, which keeps the shortest service
account ID, <namespace>-web, above the 6-character minimum, and at most 11 for the instance template
name prefixes (<namespace>-worker-instance-template-, 37 characters before the provider shortens the
suffix). Not "goog…" nor "…google…", which the bucket names do not accept. Set it only when the
deployment is created: changing it re-creates all the resources.
EOT
  type        = string
  default     = "ztl"
  nullable    = false

  validation {
    condition = (
      can(regex("^[a-z][a-z0-9-]{1,9}[a-z0-9]$", var.namespace))
      && !startswith(var.namespace, "goog")
      && !strcontains(var.namespace, "google")
    )
    error_message = "The namespace must be 3 to 11 lowercase letters, digits or dashes, starting with a letter and not ending with a dash, and must not start with \"goog\" or contain \"google\" (bucket names)."
  }

  # The certbot cloud function needs the App Engine application of the project, a project singleton
  validation {
    condition     = var.namespace == "ztl" || !var.certbot_cloud_function
    error_message = "A namespaced deployment cannot have the certbot cloud function: set certbot_cloud_function = false, or keep the default namespace."
  }
}

# Config bucket, see config_bucket.tf

variable "config_bucket_enabled" {
  description = <<EOT
Write the configuration in a GCS config bucket instead of the project metadata. Always enabled with
a namespace. Without a namespace, the images must have a ztl_admin that reads the config bucket
before it is enabled. Not with the certbot cloud function, which only knows the project metadata:
see the CHANGELOG for the migration.
EOT
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.config_bucket_enabled || !var.certbot_cloud_function
    error_message = "The certbot cloud function only reads and writes the project metadata: set config_bucket_enabled = false, or certbot_cloud_function = false and the certificate in tls_cert and tls_chain."
  }
}

variable "config_bucket_name" {
  description = "Name of an existing GCS bucket for the configuration, with uniform bucket-level access (for the IAM conditions) and versioning, and a config_bucket_prefix. Empty: the module creates one."
  type        = string
  default     = ""
  nullable    = false
}

variable "config_bucket_prefix" {
  description = "Prefix of the objects in the config bucket, ending with a slash, e.g. \"<deployment namespace>/\" in a bucket shared by the deployments of a project. Required with config_bucket_name."
  type        = string
  default     = ""
  nullable    = false

  # The IAM conditions isolate the deployments that share a bucket by their prefix: without the
  # slash, "t-t2" would also match the objects of "t-t20/".
  validation {
    condition     = var.config_bucket_prefix == "" || endswith(var.config_bucket_prefix, "/")
    error_message = "The config_bucket_prefix must end with a slash."
  }

  # Without a prefix, the service accounts could read the whole bucket.
  validation {
    condition     = var.config_bucket_name == "" || var.config_bucket_prefix != ""
    error_message = "A deployment in an existing config bucket needs a config_bucket_prefix."
  }
}

variable "namespace_tag_key" {
  description = <<EOT
Namespaced deployments only. ID (tagKeys/…) of the ztl-namespace tag key of the project: the
namespace_tag_key output of the project module. The deployment creates its value, and its service
accounts can only use the Pub/Sub subscriptions tagged with it.
EOT
  type        = string
  default     = null

  validation {
    condition     = var.namespace == "ztl" || can(regex("^tagKeys/[0-9]+$", var.namespace_tag_key))
    error_message = "A namespaced deployment needs the ID of the ztl-namespace tag key of the project (tagKeys/…), see the project module."
  }
}
