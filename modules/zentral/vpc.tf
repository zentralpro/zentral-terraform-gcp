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

  # Cloud SQL keeps its producer resources for four days after its instance is deleted, so that
  # the instance can be restored, and the connection cannot be deleted until then. With
  # destroy_all_resources, when the deletion fails for that reason, remove the VPC peering instead
  # (google provider 8.1.0 or later), so that the reserved range and the network can be deleted in
  # the same run. Only then: removing the peering cuts off every other service reached through it,
  # on a network shared with something else than this deployment.
  deletion_policy = var.destroy_all_resources ? "REMOVE_PEERING" : null
}
