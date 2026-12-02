# configure private services access

resource "google_compute_global_address" "private_ip_address" {
  name          = "${local.prefix}-private-ip-address"
  labels        = local.namespace_only_labels
  network       = var.network_id
  purpose       = "VPC_PEERING"
  address_type  = "INTERNAL"
  prefix_length = 16
}

resource "google_service_networking_connection" "private_connection" {
  network                 = var.network_id
  service                 = "servicenetworking.googleapis.com"
  reserved_peering_ranges = [google_compute_global_address.private_ip_address.name]
}
