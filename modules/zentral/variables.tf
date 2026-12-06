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
  description = "PEM CA file that can be used to authenticate origin for the non-mTLS server (like Cloudflare). Verified by nginx with the NLB, by the HTTPS proxy of the load balancer with the ALB."
  default     = "UNDEFINED"
  nullable    = false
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

# password reset

variable "password_reset_pubsub_topic" {
  description = <<EOT
The Pub/Sub topic of the password reset and invitation messages, like password_reset_sqs_queue_arn
on AWS: projects/<project>/topics/<topic>. Zentral publishes them to this topic instead of sending
the emails itself (GCPPubSubPasswordResetHandler), and something else consumes them. The web and
the worker service accounts get roles/pubsub.publisher on it. The topic is not created here. Needs a ztl_admin that reads it (com.zentral.manifest.json). Default null:
Zentral sends the emails itself.
EOT
  type        = string
  default     = null

  validation {
    condition     = var.password_reset_pubsub_topic == null || can(regex("^projects/[a-z][-a-z0-9]{4,28}[a-z0-9]/topics/[a-zA-Z][-a-zA-Z0-9_.~+%]{2,254}$", var.password_reset_pubsub_topic))
    error_message = "password_reset_pubsub_topic must be a topic ID, projects/<project>/topics/<topic>, or null."
  }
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
  description = "Removed: the certbot cloud function only reads and writes the project metadata, and the config bucket is now required. Must be false."
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = !var.certbot_cloud_function
    error_message = "The certbot cloud function only reads and writes the project metadata, and the config bucket is now required: set certbot_cloud_function = false, and the certificate in tls_cert and tls_chain, or use the Application Load Balancer. See the CHANGELOG."
  }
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
  description = "Set to true during testing to remove the db deletion protection, leave the database and its user to the deletion of the instance, allow non-empty bucket deletion, and remove the VPC peering of a held private services connection"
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
}

# Config bucket, see config_bucket.tf

variable "config_bucket_enabled" {
  description = <<EOT
Write the configuration in a GCS config bucket instead of the project metadata. Required: ztl_admin
writes the first version of the generated secrets under a lock in the config bucket. Always enabled
with a namespace. Without one, it must be set to true. The default, false, is only kept so that a
deployment still on the project metadata gets an error that points to the migration in the
CHANGELOG, instead of moving to the config bucket without it.
EOT
  type        = bool
  default     = false
  nullable    = false

  validation {
    condition     = var.config_bucket_enabled || var.namespace != "ztl"
    error_message = "ztl_admin writes the first version of the generated secrets under a lock in the config bucket: set config_bucket_enabled = true. To move an existing deployment from the project metadata, see the CHANGELOG."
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

variable "namespace_tag_value_deletion_policy" {
  description = <<EOT
Namespaced deployments only. What the destroy does with the tag value of the deployment: DELETE it,
or ABANDON it, only removed from the state, for something else to delete it after the destroy. A
binding to the value that outlived its resource (a store subscription deleted with its binding)
blocks the deletion of the value for hours or days: with DELETE, the destroy fails on it, after
deleting everything else. With ABANDON, a deployment with the same namespace cannot be created
again until the value is deleted.
EOT
  type        = string
  default     = "DELETE"

  validation {
    condition     = contains(["DELETE", "ABANDON"], var.namespace_tag_value_deletion_policy)
    error_message = "namespace_tag_value_deletion_policy must be DELETE or ABANDON."
  }
}

# Load balancer, see load_balancer.tf

variable "lb_type" {
  description = <<EOT
The load balancer of the web instances, like the AWS alb and nlb modules:
- "NLB": the network load balancer, TCP passthrough. nginx terminates TLS with the certificate of
  the deployment (tls_cert, or the certbot cloud function), and verifies the client certificates
  of the mTLS FQDN;
- "ALB": the regional external Application Load Balancer. It terminates TLS with a Certificate
  Manager certificate (lb_certificate), and connects to nginx with HTTP on port 80, like the AWS
  ALB. It verifies the client certificates of the authenticated origin pulls (origin_pull_ca_pem).
  No mTLS FQDN yet. It needs a proxy-only subnet (proxy_only_subnet_cidr).
This module creates the firewall rules of the load balancer, and the proxy-only subnet of the ALB.
Required: "ALB" with a namespace. To switch an existing deployment, see the CHANGELOG.
EOT
  type        = string
  default     = "NLB"
  nullable    = false

  validation {
    condition     = contains(["NLB", "ALB"], var.lb_type)
    error_message = "The lb_type must be \"NLB\" or \"ALB\"."
  }

  validation {
    condition     = var.namespace == "ztl" || var.lb_type == "ALB"
    error_message = "A namespaced deployment must be behind the Application Load Balancer: set lb_type = \"ALB\"."
  }

  # The mTLS FQDN needs nginx to verify the client certificates, behind the network load balancer.
  # TODO: mTLS on the ALB, with a Certificate Manager trust config and a server TLS policy.
  validation {
    condition     = var.lb_type == "NLB" || var.fqdn_mtls == "UNDEFINED"
    error_message = "No mTLS behind the Application Load Balancer yet: the mTLS FQDN needs nginx to verify the client certificates. Keep lb_type = \"NLB\", or remove fqdn_mtls."
  }

  # Behind the ALB, nginx only sees the connections of the proxies: it cannot tell whether a header
  # like CF-Connecting-IP was set by a proxy in front of the ALB or by a client connecting to the
  # ALB directly. Only X-Forwarded-For can be trusted, read from the right (real_ip_recursive): the
  # ALB appends the address of each client, a proxy in front of it included.
  validation {
    condition = (
      var.lb_type == "NLB"
      || contains(["undefined", "x-forwarded-for"], lower(coalesce(var.real_ip_header, "UNDEFINED")))
    )
    error_message = "Behind the Application Load Balancer, only X-Forwarded-For (the default) can carry the client address: remove real_ip_header. Behind Cloudflare, put the Cloudflare ranges in set_real_ip_from."
  }

  # The addresses in set_real_ip_from are the proxies in front of the ALB, e.g. Cloudflare. Trusting
  # all of them would let any client choose its address in X-Forwarded-For.
  validation {
    condition = var.lb_type == "NLB" || alltrue([
      for a in var.set_real_ip_from :
      can(cidrhost(strcontains(a, "/") ? a : (strcontains(a, ":") ? "${a}/128" : "${a}/32"), 0))
      && !endswith(a, "/0")
    ])
    error_message = "Behind the Application Load Balancer, set_real_ip_from must only have IP addresses or CIDR blocks of the proxies in front of it, e.g. the Cloudflare ranges, and not /0."
  }

  validation {
    condition     = var.lb_type == "NLB" || var.proxy_only_subnet_cidr != null
    error_message = "The Application Load Balancer needs a proxy-only subnet: set proxy_only_subnet_cidr."
  }
}

variable "lb_certificate" {
  description = <<EOT
The certificate of the Application Load Balancer, in Certificate Manager:
- "managed": a Google-managed certificate for the FQDN, with a DNS authorization, like the ACM
  certificate of the AWS ALB. Add the lb_dns_authorization_record CNAME record to the DNS zone of
  the FQDN: the certificate is issued, and renewed, once it is there. No certbot cloud function
  needed;
- "self-managed": the certificate in tls_cert, tls_chain and tls_privkey. Renewing it means
  applying again with the new one.
null: "managed" with the ALB, nothing with the NLB. Set it to "managed" with lb_type = "NLB" to
issue the certificate before the switch to the ALB.
EOT
  type        = string
  default     = null

  validation {
    condition     = var.lb_certificate == null || contains(["managed", "self-managed"], coalesce(var.lb_certificate, "-"))
    error_message = "The lb_certificate must be \"managed\", \"self-managed\", or null."
  }

  validation {
    condition = (
      var.lb_certificate != "self-managed"
      || (var.tls_cert != "UNDEFINED" && var.tls_chain != "UNDEFINED" && var.tls_privkey != "UNDEFINED")
    )
    error_message = "A self-managed certificate needs tls_cert, tls_chain and tls_privkey."
  }

  # Zentral distributes its own certificate (tls_cert) to the agents, for pinning: it is not the
  # one the load balancer serves.
  validation {
    condition = (
      var.lb_type == "NLB"
      || coalesce(var.lb_certificate, "managed") != "managed"
      || !contains(["1", "true"], lower(tostring(var.distribute_tls_server_certs)))
    )
    error_message = "distribute_tls_server_certs cannot be set with the Google-managed certificate of the Application Load Balancer: Zentral would distribute another certificate than the one the load balancer serves."
  }
}

variable "proxy_only_subnet_cidr" {
  description = <<EOT
CIDR block of the proxy-only subnet (REGIONAL_MANAGED_PROXY) of the ALB, created by this module in
the network of the deployment, e.g. "10.0.2.0/23": /26 or larger, /23 recommended by Google, not
overlapping the other subnets of the network. Required with the ALB: nginx trusts the
X-Forwarded-For header of the connections from there.
EOT
  type        = string
  default     = null

  validation {
    condition     = var.proxy_only_subnet_cidr == null || can(cidrnetmask(var.proxy_only_subnet_cidr))
    error_message = "The proxy_only_subnet_cidr must be an IPv4 CIDR block."
  }

  validation {
    condition     = var.proxy_only_subnet_cidr == null || try(tonumber(split("/", var.proxy_only_subnet_cidr)[1]) <= 26, false)
    error_message = "The proxy-only subnet needs at least 64 addresses: /26 or larger."
  }
}

variable "lb_ssl_policy_profile" {
  description = "Profile of the regional SSL policy of the ALB, with TLS 1.2 minimum, like the ELBSecurityPolicy-TLS13-1-2-2021-06 policy of the AWS ALB. See https://cloud.google.com/load-balancing/docs/ssl-policies-concepts"
  type        = string
  default     = "MODERN"
  nullable    = false

  validation {
    condition     = contains(["COMPATIBLE", "MODERN", "RESTRICTED"], var.lb_ssl_policy_profile)
    error_message = "The lb_ssl_policy_profile must be COMPATIBLE, MODERN or RESTRICTED."
  }
}

variable "lb_security_policy" {
  description = "ID of a regional Cloud Armor security policy (google_compute_region_security_policy) for the backend service of the ALB, like the WAF of the AWS ALB. null: none."
  type        = string
  default     = null
}

variable "lb_backend_timeout" {
  description = <<EOT
Seconds the ALB waits for the complete response of a web instance, upload included: a request and
response timeout, not an idle timeout like the 60s of the AWS ALB. nginx answers 504 after 60s
without a response from Zentral, and the console and API accept 500 MB uploads.
EOT
  type        = number
  default     = 300
  nullable    = false
}

variable "lb_access_logs_enabled" {
  description = "Log the requests of the ALB in Cloud Logging, like the access logs of the AWS ALB (all of them, billed by volume)."
  type        = bool
  default     = false
  nullable    = false
}
