# Changelog

All notable changes to these modules are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Versions follow the git tags (`vX.Y.Z`). Changes before `v0.2.46` are only recorded in the git history.

## [Unreleased]

## [0.5.3] - 2026-12-06

### Fixed

- `modules/zentral`: with `destroy_all_resources = true`, the destroy no longer fails on the Cloud SQL database. `google_sql_database.zentral` has `deletion_policy = "ABANDON"`, like `google_sql_user.zentral`: the database goes with the instance. Nothing orders its deletion after the web and worker instances, and Postgres refused to drop it while they were still connected ("database \"zentral\" is being accessed by other users"). The policy is read from the state: apply `destroy_all_resources = true` with this release before the destroy. A destroy that failed this way can be run again once the instances are gone.

## [0.5.2] - 2026-12-06

### Fixed

- `modules/zentral`: the destroy of a namespaced deployment is no longer blocked by its tag value. The three core worker subscriptions are bound to the namespace tag value with explicit `google_tags_tag_binding` resources (`tenant_subscription`), not the inline `tags` of `google_pubsub_subscription.tenant`. A subscription deleted with its binding, inline or explicit, leaves it behind: Pub/Sub removes it hours or days later. Until then the tag value cannot be deleted (`FAILED_PRECONDITION`, "binding … to an active or deleted resource"), and nobody can list or delete that binding. Terraform now deletes the bindings before the subscriptions and the tag value, and replaces a binding with its subscription. The worker MIG depends on the bindings and on the conditioned subscriber grant: in a namespace, the worker can only read and consume the subscriptions bound to its tag value.
- `modules/zentral`: with `destroy_all_resources = true`, the destroy is no longer blocked for four days by the private services connection. `google_service_networking_connection.private_connection` has `deletion_policy = "REMOVE_PEERING"`. Cloud SQL keeps its producer resources for four days after its instance is deleted, and `deleteConnection` fails until then ("Producer services … are still using this connection"). The provider then removes the VPC peering instead, so the reserved range and the network can be deleted in the same run. No Cloud SQL setting shortens that hold. Only with `destroy_all_resources`: on a network shared with other services, removing the peering would cut them off too.

### Added

- `modules/zentral`: `namespace_tag_value_deletion_policy`, `DELETE` (default) or `ABANDON`. With `ABANDON`, the destroy only removes the tag value of a namespaced deployment from the state, for something else to delete it after the destroy. A store subscription that Pub/Sub expired, 31 days after the deletion of its event store, leaves a binding nobody can reach, and the tag value cannot be deleted for hours or days: with `DELETE`, the destroy fails on it, after deleting everything else. The README has the fixes.

### Changed

- `modules/zentral`: the google provider floor is `~> 8.1`, the first version with `REMOVE_PEERING`. A root whose lock file has google 8.0.x needs `terraform init -upgrade`.

**No upgrade of a running namespaced deployment.** A namespaced deployment of 0.5.1 has its core subscriptions created with inline tags: this release would replace them, losing their pending messages, and fail to create their bindings, which already exist (`FAILED_PRECONDITION`, `EXISTING_BINDING`). None is running, so this is not supported: recreate such a deployment instead. A deployment without a namespace plans no change to its subscriptions.

The subscriptions of the event stores are created by Zentral with inline tags, and stay out of the Terraform state. Before destroying a namespaced deployment, delete the bindings of its subscriptions to its tag value, then its store subscriptions. The README has the commands, which also work after a destroy that already deleted the topics, and can be run again if they stopped halfway.

## [0.5.1] - 2026-12-05

### Fixed

- `modules/zentral`: a namespaced worker gets `roles/resourcemanager.tagUser` on the tag value of its deployment. Zentral creates the subscriptions of its event stores tagged with that value, and creating a tagged resource needs `resourcemanager.tagValueBindings.create` on the tag value, on top of `pubsub.subscriptions.createTagBinding`: without it, the ClickHouse store subscription was refused with a 403, no events were stored, and the ClickHouse tables were never created, so the app charts of the admin console failed with errors. A deployment where it was granted by hand plans the same binding, which is not a conflict.

## [0.5.0] - 2026-12-05

### Added

- `modules/zentral`: an optional password reset topic, `password_reset_pubsub_topic`, like `password_reset_sqs_queue_arn` in the AWS `zentral_ec2` module: the full ID of a Pub/Sub topic, `projects/<project>/topics/<topic>`, which the module does not create. Zentral publishes the password reset and invitation messages to it, with the `GCPPubSubPasswordResetHandler`, instead of sending the emails itself. The web and the worker service accounts get `roles/pubsub.publisher` on the topic: like on AWS, the worker can send the invitation of the owner at the first boot. It is written in `parameters.json`, or in the `<prefix>password_reset_pubsub_topic` project metadata item, only when set: the other deployments plan no changes. It needs ztl_admin `0.1.226` or later in the images, which keeps the `default_context` of the `password_reset_handler` of `base.json`; an older ztl_admin ignores it, and Zentral keeps sending the emails.
- A release workflow, like the zentral-terraform-aws one: on a `v*` tag, it publishes `modules.zip` (`git archive HEAD:modules`) and its manifest, `modules.zip.json`, to `s3://<AWS_BUCKET_PREFIX>-eu-central-1/zentral-terraform-gcp/<tag>/`. The manifest is a `com.zentral.manifest/v1` `terraform-modules` manifest, built by `build-manifest.py` with zentral-manifest: the repository, the tag and the commit, the modules, the archive with its sha256 and size, the Terraform floor from the `required_version` settings, and the requirements of `com.zentral.manifest.json`. A `validate` workflow runs `terraform fmt -check` and `terraform validate` on the modules, and builds the manifest, on every pull request. See Releases in the README for the GitHub variables and the roles they need.

### Changed

- `com.zentral.manifest.json`: ztl_admin `0.1.226` (the password reset topic). It is now read by `build-manifest.py`, and published in the manifest of each release.

## [0.4.0] - 2026-12-05

### Added

- `docs/upgrade-v0.2.46-nlb-to-v0.3.0-alb.md`: a playbook to upgrade a `v0.2.46` deployment on amd64 behind the network load balancer to `v0.3.0` on arm64 behind the Application Load Balancer, with the Cloudflare options, the removal of the certbot cloud function and the move to a config bucket, as rehearsed on a test project.

### Changed

- **Breaking**, `modules/zentral`: ztl_admin writes the values Zentral generates for itself, `django_secret_key`, `metrics_bearer_token`, the ClickHouse passwords and, with the ident gateway, the ident gateway challenge. Terraform creates their secrets with no version, and the values are not in the Terraform state anymore, like on AWS. Each instance service account can add a version to the generated secrets it reads, and only to those (`roles/secretmanager.secretVersionAdder` on each secret). It needs:
  - images with a ztl_admin newer than `0.1.224` (`com.zentral.manifest.json`);
  - the config bucket, now required without a namespace too (`config_bucket_enabled = true`): ztl_admin writes the first version of a secret under a lock, `<prefix>locks/<secret id>/<n>.lock`, created with `ifGenerationMatch=0`. A deployment on the project metadata, and so with the certbot cloud function, must move to the config bucket first: see `config_bucket_enabled` in `0.3.0`, and the upgrade playbook. `certbot_cloud_function` must be `false`. The bucket the module creates gets a lifecycle rule that deletes the `*.lock` objects after a day. A bucket given with `config_bucket_name` needs the same rule: `age = 1`, `matches_suffix = [".lock"]`, `with_state = "ANY"`, action `Delete`;
  - with the ident gateway, an ident gateway that accepts the challenge itself: there is no `ident_gateway_challenge_hashed` parameter anymore.

  On an existing deployment, the `random_password` resources of these values and their secret versions are forgotten, not destroyed (`removed` blocks): the values stay where they are, ztl_admin reads them, and nothing is rotated. A single apply. `api_secret` is not one of them: Zentral has not used it since v2025.10, and ztl_admin newer than `0.1.224` no longer reads it. Terraform keeps writing it, for the images with an older ztl_admin.

### Fixed

- The `0.3.0` procedure to move an existing deployment to a config bucket: it needs ztl_admin `0.1.223` or later, and `tls_cert` and `tls_chain` only with the network load balancer. Behind the Application Load Balancer, they can stay `UNDEFINED`. It also gives the monitoring downtime, and says that the project owners, editors and viewers can read the config bucket too.

## [0.3.0] - 2026-12-04

### Added

- `modules/zentral`: an optional regional external Application Load Balancer, like the AWS `alb` module, with `lb_type = "ALB"` (default `"NLB"`: the network load balancer). Required with a namespace. `lb_type` is only set in `modules/zentral`, which now also creates the firewall rules of the load balancer: the two rules of the network load balancer move from `modules/vpc` to `modules/zentral`, with two `moved` blocks to add to the root module (see below). With them, existing deployments plan no changes, except these moves and the moves of the target pool and its legacy health check, which got a `count`, to their `[0]` instance. The ALB:
  - terminates TLS with a Certificate Manager certificate (`lb_certificate`): by default a regional Google-managed certificate with a regional `PER_PROJECT_RECORD` DNS authorization, like the ACM certificate of the AWS ALB. Add the `lb_dns_authorization_record` output, a CNAME record, to the DNS zone of the FQDN (in Cloudflare: DNS only, not proxied): Google Trust Services issues and renews the certificate once it is there. Or `"self-managed"`, from `tls_cert`, `tls_chain` and `tls_privkey` (the key is a write-only argument, not stored in the state for this resource); renewing it means applying again;
  - connects to nginx with HTTP on port 80, like the AWS ALB: ztl_admin configures nginx like behind the AWS ALB when the configuration has `lb_type = "ALB"` (`zentral_lb_type` project metadata item, or `lb_type` in `parameters.json`, only written with the ALB), and takes the client address from `X-Forwarded-For`: Terraform adds the proxy-only subnet and the address of the load balancer to `nginx_http_realip`, with `real_ip_recursive`. Another `real_ip_header` (e.g. `CF-Connecting-IP`) is refused with the ALB: nginx cannot tell whether a proxy in front of the ALB or a client connecting to it directly set it. Behind Cloudflare, which appends to `X-Forwarded-For`, put the Cloudflare ranges in `set_real_ip_from`: IP addresses or CIDR blocks only, and not `/0`, with the ALB. nginx keeps the connections of the load balancer open for 620s: the ALB keeps its backend connections for 600s. Google encrypts the traffic between the proxies and the instance group backends at the network level;
  - health checks `/health_check/` on port 80 every 5s (every 35s on AWS: see the web autohealing health check below); 70s connection draining; a 300s backend timeout (`lb_backend_timeout`: a request and response timeout, not an idle timeout like on AWS); TLS 1.2 minimum (`lb_ssl_policy_profile`, default `MODERN`); port 80 redirects to HTTPS; an optional regional Cloud Armor policy (`lb_security_policy`, off by default); optional request logs (`lb_access_logs_enabled`);
  - answers some requests itself, like the listener rules of the AWS ALB: 418 for another host than the FQDN, 410 for `/favicon.ico` (204 on AWS, but these responses have a body) and the paths the AWS ALB blocks (`*.php`, `*.env`, …). A URL map cannot return a body: these are fault injection aborts, and nginx still answers `/robots.txt`;
  - uses the same static IP address as the network load balancer;
  - needs a proxy-only subnet, `proxy_only_subnet_cidr` (a `/26` or larger range of the network, e.g. `10.0.2.0/23`), which `modules/zentral` creates with the `allow-alb-proxies` and `allow-alb-health-checks` firewall rules on port 80. They replace the rules of the network load balancer (ports 80 and 443 from anywhere, health checks on port 8080);
  - needs the Certificate Manager API, `certificatemanager.googleapis.com`, and the `roles/certificatemanager.owner` role for the `terraform-infra` service account: `modules/project` now enables the API and gives the role;
  - verifies the client certificates of the authenticated origin pulls, `origin_pull_ca_pem`, instead of nginx, which only gets HTTP behind it: ztl_admin gets `"UNDEFINED"` with the ALB (`zentral_origin_pull_ca_pem` project metadata item, or `origin_pull_ca_pem` in `parameters.json`), so that nginx never asks for a client certificate. The HTTPS proxy gets a server TLS policy, `<namespace>-web-alb-origin-pull`, with `client_validation_mode = "REJECT_INVALID"` and a Certificate Manager trust config of the same name, with one trust anchor per certificate of `origin_pull_ca_pem`: a connection without a client certificate issued by one of them fails the TLS handshake, before any request. Only the HTTPS proxy: the port 80 redirect and the health checks are not affected. A new `origin_pull_ca_pem` updates the trust config in place. Removing it updates the HTTPS proxy before deleting the policy and the trust config (`create_before_destroy`). Google only accepts client certificates with the `clientAuth` extended key usage, and RSA 2048 to 4096 bit or ECDSA P-256 or P-384 keys. It needs the Network Security API, `networksecurity.googleapis.com`, and the `roles/networksecurity.editor` role for the `terraform-infra` service account: `modules/project` now enables the API and gives the role. For an existing project, see step 1 of the switch below. Setting `origin_pull_ca_pem` on an existing ALB: in our test, the ALB also rejected the valid client certificates for about 40s after the apply. Behind Cloudflare with AOP, that is about 40s of failed requests, once: do it in a quiet period;
  - needs a ztl_admin release with the GCP ALB support on the web images: `0.1.223` or later.

  Behind Cloudflare, `origin_pull_ca_pem` and [Authenticated Origin Pulls](https://developers.cloudflare.com/ssl/origin-configuration/authenticated-origin-pull/) make the ALB refuse the connections that do not come from Cloudflare (SSL/TLS mode Full or Full (strict) in Cloudflare). With the global AOP certificate of Cloudflare, shared by all its customers, Cloudflare says it "only guarantees that a request is coming from the Cloudflare network": anyone can point a Cloudflare zone at the address of the load balancer. Prefer zone-level or per-hostname AOP with your own client certificate, uploaded to Cloudflare, and the CA that issued it in `origin_pull_ca_pem`. Without AOP, a regional Cloud Armor policy (`lb_security_policy`) that only allows the Cloudflare ranges is the IP allowlist alternative: it has the same limit as the global certificate, and the other clients still complete the TLS handshake before the policy denies their requests.

  Not with the ALB: `fqdn_mtls` (no mTLS FQDN behind the ALB yet: it will need its own trust config and server TLS policy, and a second host), and `distribute_tls_server_certs` with the Google-managed certificate (Zentral would distribute another certificate than the one the load balancer serves). The `lb_type`, `lb_dns_authorization_record` and `lb_certificate_id` outputs.

  Zentral still uses a certificate and its key, when it has one (`tls_cert`, `tls_chain`, `tls_privkey`, or the certbot cloud function): to sign the configuration profiles (MDM, Santa, osquery), and for the root CA payload of the MDM enrollment profiles. Like behind the AWS ALB, where the certificate is only used for signing. Removing the certbot cloud function therefore needs another source for this certificate, or Zentral settings without it (`distribute_tls_chain = false` in the MDM app, unsigned profiles). The certbot cloud function is a first generation Cloud Function on `python310`, which GCP removes on 2027-04-04; current ztl_admin releases need Python 3.14, which only second generation functions have.

- `com.zentral.manifest.json`: what a deployment of these modules needs beside them, like in the Zentral repository: ztl_admin `0.1.223` and Zentral `v2026.5.29` in the images. Both are only needed for the config bucket, the Application Load Balancer and the namespaced deployments, which the notes say: a requirement cannot be conditional. Nothing reads this manifest yet.
- `modules/project`: `namespace_tag_key = true` creates the `ztl-namespace` tag key of a project shared by namespaced deployments, and gives the tag admin and tag user roles to the `terraform-infra` service account. Its ID is the `namespace_tag_key` output. Default `false`: nothing changes.
- `modules/zentral`: tenant-scoped IAM for the namespaced deployments, so that several of them can share a GCP project. A deployment in the default namespace is alone in its project and keeps its authoritative project-wide bindings: it plans no changes (the bindings that got a `count` move to their `[0]` instance). With a namespace:
  - every project-wide grant is a `google_project_iam_member`: no deployment removes the members of another one;
  - `roles/cloudsql.client` has an IAM condition on the Cloud SQL instance of the deployment;
  - no `roles/pubsub.editor` on the project. Like the AWS SQS queues, Terraform creates the subscriptions of the core workers, `<namespace>-raw-events-subscription`, `<namespace>-events-subscription` and `<namespace>-process-enriched-events-subscription`, and Zentral creates the `<namespace>-<slug>-store-enriched-events-subscription` subscriptions of its event stores. Pub/Sub has no IAM conditions on the resource names, but it has them on the tags: the subscriptions are tagged with the value of the deployment for the `ztl-namespace` tag key of the project (`namespace_tag_key`, required with a namespace: the `namespace_tag_key` output of the `project` module, see below). The web and worker service accounts can publish to the topics of the deployment. The worker service account can create subscriptions in the project, attached to the enriched events topic of the deployment only, and can only consume, read and update the subscriptions with the tag value of the deployment. Zentral needs the `subscription_id_prefix` and `subscription_tags` options of its `google_pubsub` queues backend, which ztl_admin sets from `parameters.json`, and must check the topic of an existing subscription. Pub/Sub does not check the tag value given when a subscription is created, so a deployment can create a subscription on its own topic with the tag value of another one: that only gives its own events away. The subscriptions Zentral creates are not in the Terraform state, and a tag value with bindings cannot be deleted: before destroying a namespaced deployment, delete the subscriptions of its enriched events topic (`gcloud pubsub topics list-subscriptions <namespace>-enriched-events-topic`);
  - no `logging.viewer`, `logging.viewAccessor` and `monitoring.viewer` for the monitoring service account: they cannot be scoped to a deployment. The project owners keep their own access;
  - no external admins (`external_admins` must be empty): their roles are project-wide;
  - the monitoring module subscription alerts only cover the subscriptions of the deployment.

  With a config bucket (namespaced or not), the service discovery role only has `compute.instances.list`, for the monitoring service account only: ztl_admin reads Cloud SQL, Redis, the buckets and the addresses from `parameters.json`. `compute.instances.list` cannot be scoped, so the monitoring instance of a namespaced deployment can still list all the instances of the project (names, addresses, labels, metadata), not their data. The worker Prometheus ports are read with `compute.instances.getGuestAttributes`, granted with an IAM condition on the names of the worker instances of the deployment.
- `modules/zentral`: a config bucket, like the S3 config bucket of the AWS `zentral_ec2` module, instead of the project metadata. Every VM of a project can read the project metadata through the metadata server, without any IAM check, so the deployments that share a project would read each other's configuration. Mandatory with a namespace; without one, enabled with `config_bucket_enabled = true` (default `false`: existing deployments plan no changes: Terraform moves the project metadata items, which got a `count`, to their `[0]` instance by itself). Same variables as on AWS: `config_bucket_name` (default `""`: the module creates `<namespace>-config-<project>`, with uniform bucket-level access, public access prevention and versioning) and `config_bucket_prefix` (default `""`; ending with `/`, and required with `config_bucket_name`, e.g. `<deployment namespace>/`; the existing bucket needs uniform bucket-level access and versioning). The instances run `ztl_admin --set-sd-config-bucket … --set-sd-config-bucket-prefix … setup`, like on AWS. Under the prefix:
  - `parameters.json`: the small values that were project metadata items, and what Terraform knows about the deployment, so that ztl_admin does not need to list the project resources: the Cloud SQL connection name, the Redis host, the bucket names, the monitoring and ClickHouse addresses, the Pub/Sub topics, the KMS key ring and key, the zones of the region;
  - `base.json`, `ident_gateway_config.json`, `tls_cert`, `tls_chain`, `tls_cachain`, `mdm_cachain`, `igw_ra_cert`, when set;
  - `auto_cachain`: not written by Terraform;
  - `locks/`: for the write-once lock objects of the secrets written by ztl_admin.

  Only the service accounts of the deployment can read the objects under its prefix (an IAM condition on the prefix when there is one), besides the project owners, editors and viewers, through the default legacy bucket roles. The instance service accounts can create objects under `locks/`. The `config_bucket_name` and `config_bucket_prefix` outputs, and, for the TLS automation, like on AWS, the `tls_privkey_secret`, `tls_cert_bucket`, `tls_cert_bucket_key` and `tls_chain_bucket_key` outputs. Without a config bucket, the last three are null.

  It needs ztl_admin with config bucket support on all the images. It cannot be enabled with the certbot cloud function (`certbot_cloud_function = true`): the default certbot archive, ztl_admin `v0.1.148` on `python310`, only reads and writes the project metadata, and the first gen Cloud Functions have no Python 3.14 runtime for a newer one. A deployment with the certbot cloud function stays on the project metadata. To move an existing deployment without a namespace and without the certbot cloud function:
  1. upgrade the images to ztl_admin `0.1.223` or later, which has config bucket support. It still reads the project metadata without `--set-sd-config-bucket`;
  2. set `config_bucket_enabled = true`, then apply. With the network load balancer, nginx terminates TLS: also set `tls_cert` and `tls_chain` if they are not set. Terraform removes the project metadata items (one at a time, about 10s each), and writes `<prefix>tls_cert` and `<prefix>tls_chain` when these variables are set. Behind the Application Load Balancer, they can stay `UNDEFINED`: ztl_admin only needs them for the TLS termination. The web and worker instance templates are replaced: the new instances read the config bucket, and the old ones keep serving until the new ones are healthy;
  3. replace the monitoring (and ClickHouse) instances right after the apply (`terraform apply -replace=…`, their data disks are kept). They ignore the changes of their startup script, and read the project metadata items that the apply removed until they are replaced. The apply also reduces the service discovery role to `compute.instances.list`, for the monitoring service account only, so their ztl_admin cannot list Cloud SQL, Redis and the zones any more. The monitoring instance is down for about 1.5 minutes: Prometheus misses one scrape.

- `modules/zentral`, `modules/vpc`, `modules/monitoring`: a `namespace` variable, the prefix of the resource names, like the `name` of the AWS `zentral_ec2` module. The SaaS tenants use `t-<tenant namespace>`, like on AWS, to run several of them in the same GCP project. 3 to 11 lowercase letters, digits or dashes, starting with a letter, and not `goog…` nor `…google…`, so that all the names fit: at least 3 keeps the shortest service account ID, `<namespace>-web`, above the 6-character minimum, at most 11 keeps the instance template name prefixes within 37 characters, and the bucket names do not accept `goog`. The default, `ztl`, keeps all the names and changes nothing: existing deployments plan no changes. Set it only when the deployment is created. With another namespace, e.g. `t-a1b2c3`:
  - the resources are named `t-a1b2c3-…` instead of `ztl-…`, the firewall rules `t-a1b2c3-allow-…`, and the network `t-a1b2c3-network` instead of `zentral`;
  - the service accounts are `t-a1b2c3-<role>`, because `<namespace>-<role>-service-account` would not fit in 30 characters;
  - the KMS key rings get a random suffix, `t-a1b2c3-secret-engine-<hex>`, because a key ring can never be deleted: a re-created deployment gets new ones. The custom roles are `t_a1b2c3_<hex>_<Role>`, because a deleted role ID cannot be reused for 37 days;
  - the configuration is written in a config bucket instead of the project metadata (see below), and `VmDnsSetting` is left alone: it belongs to the deployment that owns the project;
  - the instances run `ztl_admin --set-sd-namespace t-a1b2c3 … setup`, like on AWS;
  - the resources that support labels get a `ztl-namespace` label, like the `ZentralNamespace` tag on AWS;
  - the monitoring alerts only cover the resources of the deployment, except the Pub/Sub subscriptions, whose names Zentral does not namespace.

  A deployment in the default namespace must not share its project with the deployments of other namespaces. A namespace other than the default cannot be set with the certbot cloud function (`certbot_cloud_function = true`): the function needs the App Engine application of the project, a project singleton.

  A namespaced deployment needs ztl_admin with namespace support on all its images.
- `modules/zentral`: support for the Google Axion arm64 machine series N4A and C4A (`n4a-*`, `c4a-*`), in addition to T2A. For these series, the instances use the `ztl-<role>-arm64` image families. For the series that only support Hyperdisk (N4A, C4A, N4, C4, N4D, C4D):
  - the boot and data disks are `hyperdisk-balanced` instead of `pd-ssd`;
  - the Grafana data disk is 4 GB instead of 1 GB, the Hyperdisk minimum;
  - the network interfaces use gVNIC.

  Nothing changes for the other machine series, the default `t2d-standard-1` included.
- `modules/zentral`: the `monitoring_prometheus_data_disk_snapshot` and `monitoring_grafana_data_disk_snapshot` variables. They create the monitoring data disks from snapshots, to keep the data when the disks are replaced. Changing them on an existing disk does nothing.
- `modules/zentral`: an optional ClickHouse instance for the Zentral ClickHouse event store, with `clickhouse_instance_count = 1` (default `0`). It needs ztl_admin 0.1.220 or later on all the images. The module creates:
  - the `ztl-clickhouse` instance, arm64 only (`clickhouse_machine_type`, default `n4a-standard-1`), with a reserved internal address and a `clickhouse` data disk (`clickhouse_data_disk_size`, default 100 GB);
  - its service account, with the service discovery, log writer and metric writer roles;
  - the `ztl-clickhouse-{default,grafana,zentral}-password` secrets, generated by Terraform. The monitoring service account can read the `grafana` password, and the web and worker service accounts the `zentral` one;
  - firewall rules: port 8123 from the web and worker instances, ports 9000 and 9363 from the monitoring instance.

  The ClickHouse store must also be provisioned in `base.json`, in `apps."zentral.core.stores".provisioning.stores`, for example:

  ```json
  "clickhouse": {
    "name": "ClickHouse",
    "backend": "CLICKHOUSE",
    "admin_console": true,
    "clickhouse_kwargs": {"ttl_days": 90, "batch_size": 100}
  }
  ```

  ztl_admin fills in the connection settings.
- `modules/zentral`: the `clickhouse_ip` output.
- `modules/zentral`: guest attributes are enabled on the worker instances, and the `ztlServiceDiscovery` role can read them (`compute.instances.getGuestAttributes`). ztl_admin publishes the Prometheus ports of the workers there, so the monitoring instance scrapes the workers that actually run, such as the ClickHouse store worker. Applying this replaces the worker instance template, so the worker instances are replaced with a rolling update.

- `modules/zentral`: the `db_max_connections` variable sets the PostgreSQL `max_connections` flag of the Cloud SQL instance. The default, `null`, keeps the Cloud SQL default, which is 100 for `db-custom-1-3840`, and changes nothing. **Setting or changing it restarts the Cloud SQL instance.** During a rolling update of the web instances, up to `web_mig_target_size + 3` web instances run at the same time. Each one holds up to 4 database connections per gunicorn worker, and ztl_admin runs 8 workers on a 4 GB web instance, 2 on a 2 GB one. With 4 GB web instances, a rolling update can exceed 100 connections: new instances then fail their health checks, and a new worker's setup can fail. Use a 2 GB web machine type (`n4a-highcpu-1`), set `db_max_connections` (for example `200`), or both.

### Changed

- **Breaking:** all modules now require the `hashicorp/google` provider `~> 8.0`. Before, it was `~> 3.65`, or `~> 5.11` for `modules/project`.
- **Breaking:** all modules now require Terraform or OpenTofu `>= 1.11`.
- `modules/zentral`: the autohealing health check of the web managed instance group needs 3 successes instead of 1 (at least 20s). During a rolling update, the group deletes an old web instance as soon as this check passes on a new one, and does not wait for the load balancer: before, the load balancer could still see the new instances as unhealthy, and answer 503 for a few seconds. The load balancer health checks now see a new instance as healthy first.
- `modules/zentral`: the Cloud SQL instance now uses `ssl_mode = "TRUSTED_CLIENT_CERTIFICATE_REQUIRED"` instead of `require_ssl = true`, which provider 6.0.1 removed. The GCP API maps the old setting to this same mode, so the instance does not change.
- `modules/zentral`: `project` is now set on every `google_project_iam_member` and `google_project_iam_binding`, as provider 4.0 requires. Its value is the provider project, which provider 3.x used implicitly, so the state does not change.
- `modules/zentral`: Terraform now ignores changes to `enable_dataplex_integration` on the Cloud SQL instance. Provider 3.x did not know this setting, and GCP enables it by default on recently created instances. Each instance keeps its current value.

### Removed

- **Breaking:** `modules/zentral`: the Vault and EK (Elasticsearch + Kibana) instances, and everything they used: the `vault_*` and `ek_*` variables, their service accounts, disks, addresses, images, secret accesses, the `ztl-elastic-<project>` bucket, the `ztl-ek-private-key` secret and the EK service account key, the Vault KMS auto-unseal key ring and crypto key, the `ztlVault` and `ztlVaultKMSUnseal` custom roles, and the `zentral_vault_kms_unseal_*` project metadata keys. `modules/vpc`: the `allow-elastic`, `allow-kibana` and `allow-web-vault` firewall rules. The `zentral_ek_instance_count` project metadata key stays, set to `0`, because ztl_admin still requires it.
  - Remove `ek_instance_count` and the other `ek_*` / `vault_*` arguments from the root module. **`ek_instance_count` used to default to `1`**: a deployment that never set it to `0` has an EK instance, and the next apply destroys it, with its Elasticsearch data disk and the backup bucket. Move the events to another store first.
  - A deployment with `vault_instance_count = 1` loses its Vault instance and data. The ident gateway of a GCP deployment uses Vault as its CA, and ztl_admin has no other CA backend on GCP yet.
  - GCP never deletes a KMS key ring: Terraform only removes `ztl-vault-kms-auto-unseal` from the state, and the key ring stays in the project.
  - Deploy images with a ztl_admin release that no longer requires the `zentral_vault_kms_unseal_*` project metadata keys **before** applying this version: older ztl_admin releases report them as missing.
- **Breaking:** `modules/project`: the `add_required_es_roles` variable, and the `roles/iam.serviceAccountKeyAdmin` role it gave the Terraform service account for the EK service account key. Remove `add_required_es_roles` from the root module: the next apply removes the role.

### Upgrade notes

1. Run `terraform init -upgrade` (or `tofu init -upgrade`) to install the new providers, then commit the updated `.terraform.lock.hcl`.
2. The first `plan` shows in-place updates that only add `terraform_labels` to these resources:
   - the web and worker instance templates
   - the monitoring instance
   - the `zentral` and `dist` buckets

   This is the one-time labels migration of google provider 5.0. These labels are already set on the resources in GCP, so applying the plan only updates the Terraform state. It does not replace instances or start a rolling update of the managed instance groups.
3. Check that the plan contains no other changes. On an older Cloud SQL instance, review any change to a `settings` attribute before you apply.
4. Since provider 6.0, new resources get the `goog-terraform-provisioned = true` label, starting with the next instance template. To turn this off, set `add_terraform_attribution_label = false` in your `provider "google"` block.
5. Since provider 7.0, `google_project_service.disable_on_destroy` defaults to `false`. The example already sets it explicitly.
6. `modules/project`: since provider 6.0, `google_project` cannot be deleted by default (`deletion_policy = "PREVENT"`).

Do not add `ignore_changes` on `labels` to silence these diffs. ztl_admin relies on two labels:

- The Prometheus service discovery on the monitoring instance selects the web and worker instances by `ztl-sa-short-name`.
- The service discovery finds the `zentral` and `dist` buckets by their `usage` label.

### Moving an existing deployment to arm64 (N4A)

Changing the web and worker machine types replaces the instance templates. The managed instance groups then replace the instances with a rolling update, and the old instances stay in the load balancer until the new ones are ready.

The monitoring instance, its boot disk and its two data disks are replaced, because a `pd-ssd` disk cannot become a Hyperdisk. To keep the Prometheus history and the Grafana data:

1. Stop the monitoring instance, and snapshot its two data disks:

   ```bash
   gcloud compute instances stop ztl-monitoring --zone ZONE
   gcloud compute snapshots create ztl-monitoring-prometheus-data-YYYYMMDD --source-disk ztl-monitoring-prometheus-data --source-disk-zone ZONE
   gcloud compute snapshots create ztl-monitoring-grafana-data-YYYYMMDD --source-disk ztl-monitoring-grafana-data --source-disk-zone ZONE
   ```

2. Set the machine types, and the snapshots, in the `zentral` module:

   ```hcl
   web_machine_type        = "n4a-standard-1"
   worker_machine_type     = "n4a-standard-1"
   monitoring_machine_type = "n4a-standard-1"

   monitoring_prometheus_data_disk_snapshot = "ztl-monitoring-prometheus-data-YYYYMMDD"
   monitoring_grafana_data_disk_snapshot    = "ztl-monitoring-grafana-data-YYYYMMDD"
   ```

   If you pin the images (`*_image` or `*_image_id`), pin `arm64` images.
3. Run `plan`, and check that the new data disks are created from the snapshots, then `apply`. The new Grafana data disk is 4 GB, but its filesystem is the 1 GB one of the snapshot: ztl_admin `0.1.224` or later grows it when it mounts the disk. With an older release, grow it by hand on the monitoring instance (`sudo resize2fs` on the Grafana data disk device, while it is mounted).
4. Once the monitoring instance works, delete the snapshots and remove the two variables. Once the disks exist, removing the variables does not change anything.

The disk utilization alert of `modules/monitoring` now covers the root partition of both disk interfaces (`/dev/sda1` and `/dev/nvme0n1p1`). Applying it updates the alert policy in place.

### Moving the firewall rules of the load balancer to `modules/zentral`

The `allow-http-https` and `allow-network-lb-health-checks` firewall rules of the network load balancer are now created by `modules/zentral`, with the other resources of the load balancer. Before the first `plan` with this release, add these two blocks to the root module, next to the `vpc` and `zentral` modules (in the example):

```hcl
moved {
  from = module.vpc.google_compute_firewall.allow-http-https
  to   = module.zentral.google_compute_firewall.allow-http-https[0]
}

moved {
  from = module.vpc.google_compute_firewall.allow-network-lb-health-checks
  to   = module.zentral.google_compute_firewall.allow-network-lb-health-checks[0]
}
```

Use the names of your modules if they are not `vpc` and `zentral`. The `plan` must only move the two rules, and change nothing else in them. Without these blocks, it destroys the two rules in `modules/vpc` and creates them again, with the same names, in `modules/zentral`: the apply can fail because the rules already exist, or cut the traffic of the network load balancer until they are created again.

### Moving an existing deployment to the Application Load Balancer

The switch replaces the forwarding rule of the static IP address: the DNS records do not change. The web instances are replaced at the same time, because nginx does not work the same way behind the two load balancers: **the service is down from the deletion of the network load balancer forwarding rule until the first new web instance passes the ALB health check, and degraded until the rolling update is done.** Plan it as a maintenance window.

1. Build and deploy images with a ztl_admin release that has the GCP ALB support. Behind the network load balancer, nothing changes. Apply `modules/project`: it enables the Certificate Manager API, `certificatemanager.googleapis.com`, and gives the `roles/certificatemanager.owner` role to the `terraform-infra` service account. If the project is not managed with `modules/project`, enable the API by hand (`gcloud services enable certificatemanager.googleapis.com --project PROJECT_ID`), or with a separate `google_project_service` resource in the root module that no module depends on. With `origin_pull_ca_pem`, the same for the Network Security API, `networksecurity.googleapis.com`, and the `roles/networksecurity.editor` role of the service account that applies the root module. **Do not add them to a `google_project_service` resource that the modules depend on**, like the `service` list of the example: with a change pending on it, Terraform reads all the data sources of the modules at apply time, and plans to replace most of the deployment.
2. Issue the certificate before the switch. In the `zentral` module:

   ```hcl
   lb_certificate = "managed"
   ```

   Apply: it only creates the DNS authorization and the certificate. Right after, add the `lb_dns_authorization_record` output to the DNS zone of the FQDN, a CNAME record (DNS only in Cloudflare, and the only record on that name), and wait until the certificate is `ACTIVE`. It can take about an hour. Recreate it (`terraform apply -replace='module.zentral.google_certificate_manager_certificate.web_managed[0]'`) only if it is `FAILED`, or still not `ACTIVE` after more than an hour:

   ```bash
   gcloud certificate-manager certificates describe ztl-web-certificate --location REGION --format 'value(managed.state)'
   ```

3. Remove `fqdn_mtls` and `distribute_tls_server_certs`, if they are set. `origin_pull_ca_pem` can stay: the ALB verifies the client certificates from the switch on. Then, in the `zentral` module, the ALB and an unused range of the network for its proxy-only subnet:

   ```hcl
   lb_type                = "ALB"
   proxy_only_subnet_cidr = "10.0.2.0/23"
   ```

   `lb_certificate` can stay, or be removed: `"managed"` is the default with the ALB. Run `plan`: it must replace `google_compute_forwarding_rule.web`, on the same address, and the web instance template, create the proxy-only subnet and the two firewall rules of the ALB, and destroy the target pool, its health check and the two firewall rules of the network load balancer. Apply. Terraform builds the ALB, deletes the network load balancer forwarding rule, and creates the ALB one on the same address. The web managed instance group replaces the instances: the old ones fail the ALB health check (port 80 only redirects to HTTPS), the new ones get the ALB configuration.
4. Check `https://FQDN`, the certificate (issued by Google Trust Services), the client addresses in the nginx access log, and the health of the instances in the backend service:

   ```bash
   gcloud compute backend-services get-health ztl-web-alb-backend-service --region REGION
   ```
