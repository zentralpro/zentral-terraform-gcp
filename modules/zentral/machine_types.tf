# Per-role machine series, CPU architecture, disk type and NIC type,
# derived from the machine types.

locals {
  # arm64 machine series. The instances use the "<role>-arm64" image families.
  arm64_machine_series = ["t2a", "c4a", "n4a"]

  # machine series that only support Hyperdisk, and need gVNIC.
  hyperdisk_machine_series = ["c4", "c4a", "c4d", "n4", "n4a", "n4d"]

  machine_types = {
    clickhouse = var.clickhouse_machine_type
    ek         = var.ek_machine_type
    monitoring = var.monitoring_machine_type
    vault      = var.vault_machine_type
    web        = var.web_machine_type
    worker     = var.worker_machine_type
  }

  machine_series = { for role, machine_type in local.machine_types : role => split("-", machine_type)[0] }

  # suffix of the image family
  image_family_suffix = {
    for role, series in local.machine_series : role => contains(local.arm64_machine_series, series) ? "-arm64" : ""
  }

  use_hyperdisk = { for role, series in local.machine_series : role => contains(local.hyperdisk_machine_series, series) }

  # boot and data disk type
  disk_type = { for role, hyperdisk in local.use_hyperdisk : role => hyperdisk ? "hyperdisk-balanced" : "pd-ssd" }

  # null keeps the API default (VIRTIO_NET) for the older machine series
  nic_type = { for role, hyperdisk in local.use_hyperdisk : role => hyperdisk ? "GVNIC" : null }

  # minimum size of a hyperdisk-balanced disk, in GB
  hyperdisk_min_size = 4
}
