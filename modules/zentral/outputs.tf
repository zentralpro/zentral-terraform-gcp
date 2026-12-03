output "fqdn" {
  value = var.fqdn
}

output "fqdn_mtls" {
  value = var.fqdn_mtls
}

output "lb_ip" {
  value = google_compute_address.zentral.address
}

output "lb_type" {
  value       = var.lb_type
  description = "The load balancer type, NLB or ALB"
}

output "lb_dns_authorization_record" {
  value       = one(flatten(google_certificate_manager_dns_authorization.web[*].dns_resource_record))
  description = "With the Google-managed certificate of the ALB, the CNAME record (name, type, data) to add to the DNS zone of the FQDN, for the issuance and the renewals of the certificate. null without one."
}

output "lb_certificate_id" {
  value       = local.lb_certificate_id
  description = "ID of the Certificate Manager certificate of the ALB, or null"
}

output "dist_bucket" {
  value = google_storage_bucket.dist.name
}

output "clickhouse_ip" {
  value       = one(google_compute_address.clickhouse[*].address)
  description = "Private IP address of the ClickHouse instance, or null"
}

output "config_bucket_name" {
  value       = local.config_bucket_name
  description = "Name of the config bucket, or null without one"
}

output "config_bucket_prefix" {
  value       = local.config_bucket_enabled ? var.config_bucket_prefix : null
  description = "Prefix of the objects in the config bucket, or null without one"
}

# for TLS automation, like the AWS zentral_ec2 module

output "tls_privkey_secret" {
  value       = google_secret_manager_secret.tls_privkey.id
  description = "Resource name of the Secret Manager secret of the TLS private key"
}

output "tls_cert_bucket" {
  value       = local.config_bucket_name
  description = "Name of the bucket of the TLS certificate, or null without a config bucket"
}

output "tls_cert_bucket_key" {
  value       = local.config_bucket_enabled ? "${var.config_bucket_prefix}tls_cert" : null
  description = "Name of the TLS certificate object, or null without a config bucket"
}

output "tls_chain_bucket_key" {
  value       = local.config_bucket_enabled ? "${var.config_bucket_prefix}tls_chain" : null
  description = "Name of the TLS chain object, or null without a config bucket"
}
