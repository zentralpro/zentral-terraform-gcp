# The project metadata items got a count with the config bucket: they keep their state.

moved {
  from = google_compute_project_metadata_item.admin_email
  to   = google_compute_project_metadata_item.admin_email[0]
}

moved {
  from = google_compute_project_metadata_item.admin_username
  to   = google_compute_project_metadata_item.admin_username[0]
}

moved {
  from = google_compute_project_metadata_item.base_json
  to   = google_compute_project_metadata_item.base_json[0]
}

moved {
  from = google_compute_project_metadata_item.fqdn
  to   = google_compute_project_metadata_item.fqdn[0]
}

moved {
  from = google_compute_project_metadata_item.fqdn_mtls
  to   = google_compute_project_metadata_item.fqdn_mtls[0]
}

moved {
  from = google_compute_project_metadata_item.tls_cert
  to   = google_compute_project_metadata_item.tls_cert[0]
}

moved {
  from = google_compute_project_metadata_item.tls_chain
  to   = google_compute_project_metadata_item.tls_chain[0]
}

moved {
  from = google_compute_project_metadata_item.auto_cachain
  to   = google_compute_project_metadata_item.auto_cachain[0]
}

moved {
  from = google_compute_project_metadata_item.tls_cachain
  to   = google_compute_project_metadata_item.tls_cachain[0]
}

moved {
  from = google_compute_project_metadata_item.mdm_cachain
  to   = google_compute_project_metadata_item.mdm_cachain[0]
}

moved {
  from = google_compute_project_metadata_item.distribute_tls_server_certs
  to   = google_compute_project_metadata_item.distribute_tls_server_certs[0]
}

moved {
  from = google_compute_project_metadata_item.nginx_http_realip
  to   = google_compute_project_metadata_item.nginx_http_realip[0]
}

moved {
  from = google_compute_project_metadata_item.origin_pull_ca_pem
  to   = google_compute_project_metadata_item.origin_pull_ca_pem[0]
}

moved {
  from = google_compute_project_metadata_item.collect_nginx_access_log
  to   = google_compute_project_metadata_item.collect_nginx_access_log[0]
}

moved {
  from = google_compute_project_metadata_item.geolite2_account_id
  to   = google_compute_project_metadata_item.geolite2_account_id[0]
}

moved {
  from = google_compute_project_metadata_item.ek_instance_count
  to   = google_compute_project_metadata_item.ek_instance_count[0]
}

moved {
  from = google_compute_project_metadata_item.vm_dns_setting
  to   = google_compute_project_metadata_item.vm_dns_setting[0]
}

moved {
  from = google_compute_project_metadata_item.default_from_email
  to   = google_compute_project_metadata_item.default_from_email[0]
}

moved {
  from = google_compute_project_metadata_item.smtp_relay_host
  to   = google_compute_project_metadata_item.smtp_relay_host[0]
}

moved {
  from = google_compute_project_metadata_item.smtp_relay_user
  to   = google_compute_project_metadata_item.smtp_relay_user[0]
}

moved {
  from = google_compute_project_metadata_item.smtp_allowed_recipient_domains
  to   = google_compute_project_metadata_item.smtp_allowed_recipient_domains[0]
}

moved {
  from = google_compute_project_metadata_item.crowdstrike_deb
  to   = google_compute_project_metadata_item.crowdstrike_deb[0]
}

moved {
  from = google_compute_project_metadata_item.xagt_deb
  to   = google_compute_project_metadata_item.xagt_deb[0]
}

moved {
  from = google_compute_project_metadata_item.xagt_config
  to   = google_compute_project_metadata_item.xagt_config[0]
}

moved {
  from = google_compute_project_metadata_item.nessus_deb
  to   = google_compute_project_metadata_item.nessus_deb[0]
}

moved {
  from = google_compute_project_metadata_item.nessus_groups
  to   = google_compute_project_metadata_item.nessus_groups[0]
}

moved {
  from = google_compute_project_metadata_item.ident_gateway_challenge_hashed
  to   = google_compute_project_metadata_item.ident_gateway_challenge_hashed[0]
}

moved {
  from = google_compute_project_metadata_item.secret_engine_kms_key_ring
  to   = google_compute_project_metadata_item.secret_engine_kms_key_ring[0]
}

moved {
  from = google_compute_project_metadata_item.secret_engine_kms_crypto_key
  to   = google_compute_project_metadata_item.secret_engine_kms_crypto_key[0]
}

moved {
  from = google_compute_project_metadata_item.ident_gateway_config_json
  to   = google_compute_project_metadata_item.ident_gateway_config_json[0]
}

moved {
  from = google_compute_project_metadata_item.igw_ra_cert
  to   = google_compute_project_metadata_item.igw_ra_cert[0]
}
