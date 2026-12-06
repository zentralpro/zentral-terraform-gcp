resource "random_password" "db" {
  length = 17
}

resource "random_id" "master_db_suffix" {
  byte_length = 3
}

resource "google_sql_database_instance" "zentral" {
  name             = "${local.prefix}-master-${random_id.master_db_suffix.hex}"
  database_version = var.db_version

  settings {
    tier        = var.db_tier
    user_labels = local.namespace_only_labels
    ip_configuration {
      ipv4_enabled    = false
      private_network = var.network_id
      # require_ssl was removed in google provider 6.0.1.
      # TRUSTED_CLIENT_CERTIFICATE_REQUIRED is what require_ssl = true maps to.
      ssl_mode = "TRUSTED_CLIENT_CERTIFICATE_REQUIRED"
    }
    backup_configuration {
      enabled    = var.db_backup_enabled
      start_time = var.db_backup_start_time
      backup_retention_settings {
        retained_backups = var.db_backup_count
        retention_unit   = "COUNT"
      }
      point_in_time_recovery_enabled = var.db_point_in_time_recovery_enabled
      transaction_log_retention_days = var.db_transaction_log_retention_days
    }

    # Changing max_connections restarts the instance.
    dynamic "database_flags" {
      for_each = var.db_max_connections == null ? [] : [var.db_max_connections]
      content {
        name  = "max_connections"
        value = tostring(database_flags.value)
      }
    }
  }

  deletion_protection = var.destroy_all_resources != true

  lifecycle {
    ignore_changes = [
      # Unknown to google provider 3.x, and enabled by default by GCP on recently
      # created instances. Keep whatever value the instance already has.
      settings[0].enable_dataplex_integration,
    ]
  }

  depends_on = [
    google_service_networking_connection.private_connection
  ]
}

resource "google_sql_database" "zentral" {
  name     = "zentral"
  instance = google_sql_database_instance.zentral.name

  # With destroy_all_resources, the database and the user are left to the deletion of the instance.
  # Nothing orders their deletion after the web and worker instances, which can still be connected:
  # Postgres refuses to drop a database with sessions ("being accessed by other users"), or a user
  # that owns objects.
  deletion_policy = var.destroy_all_resources ? "ABANDON" : null
}

resource "google_sql_user" "zentral" {
  name            = "zentral"
  instance        = google_sql_database_instance.zentral.name
  password        = random_password.db.result
  deletion_policy = var.destroy_all_resources ? "ABANDON" : null
}
