output "fqdn" {
  value = var.fqdn
}

output "fqdn_mtls" {
  value = var.fqdn_mtls
}

output "lb_ip" {
  value = google_compute_address.zentral.address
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
