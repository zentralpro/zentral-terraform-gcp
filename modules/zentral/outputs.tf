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
