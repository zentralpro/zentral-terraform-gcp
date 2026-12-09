# Upgrading from v0.2.46 (NLB, amd64) to v0.3.0 (ALB, arm64)

2026-12-04

This playbook takes a deployment of these modules at `v0.2.46`, on amd64 instances behind the network load balancer (NLB), to `v0.3.0`, on Google Axion arm64 (N4A) instances behind the regional external Application Load Balancer (ALB). It was rehearsed on a test project: a `v0.2.46` deployment with the certbot cloud function, upgraded with the steps below. It covers the three ways to run behind Cloudflare: not proxied, proxied, and proxied with Authenticated Origin Pulls.

The [CHANGELOG](../CHANGELOG.md) is the reference for each change. This playbook puts them in order, with what we measured.

## Tested versions

| Component | Version |
|---|---|
| zentral-terraform-gcp | `v0.3.0` |
| Zentral | `v2026.5.29` |
| ztl_admin | [`v0.1.224`](https://github.com/zentralpro/ztl_admin/releases/tag/v0.1.224) |
| zentral-images | `b9fd6f6` ("Bump ztl_admin to 0.1.224") |
| Terraform | `>= 1.11` (or OpenTofu `>= 1.11`) |
| hashicorp/google provider | `~> 8.0` |

ztl_admin `0.1.224` matters for this upgrade:

- it grows the filesystem of a data disk restored from a smaller snapshot (the Grafana disk, see phase 1);
- it retries the service discovery errors at boot for up to 5 minutes. In the rehearsal, an older release left one of four new instances stuck in its setup after transient errors from the Google APIs.

## Overview

| Phase | What | Service impact (measured) |
|---|---|---|
| 0 | Build the arm64 images | none |
| 1 | Upgrade apply: v0.3.0, arm64, monitoring snapshots, ALB certificate | web: 1 failed request (1 request per second probe) during the rolling update; monitoring: offline from its stop until the apply recreates it |
| 2 | DNS authorization of the certificate, wait for `ACTIVE` | none (38 minutes in the rehearsal) |
| 3 | Choose the Cloudflare option | none |
| 4 | Switch to the ALB, in a maintenance window | **outage of about 3m45s**, maybe about 40s more with Authenticated Origin Pulls kept at the switch (not rehearsed) |
| 5 | Optional: Authenticated Origin Pulls on the ALB, if not kept at the switch | about 40s of rejected requests, once |
| 6 | Remove the certbot cloud function | none (no failed request during the web rolling update) |
| 7 | Move the configuration to a config bucket | web: none (no failed request during the rolling updates); monitoring: down about 1.5 minutes |
| 8 | Cleanup | none |

## Before you start

Check the root module for these, because v0.3.0 removes or refuses them:

- **EK (Elasticsearch + Kibana).** `ek_instance_count` used to default to `1`. If your root never set it to `0`, there is an EK instance, and the upgrade destroys it with its data disk and backup bucket. Move the events to another store first.
- **Vault.** The Vault instance is removed. If your root pins `vault_image` (all the `ztl-vault` images are deprecated, and a `v0.2.46` root does not plan without a pin), the pin goes away with the other `vault_*` arguments.
- **`fqdn_mtls`.** There is no mTLS FQDN behind the ALB yet. A deployment that uses it stays on the NLB: do phases 0, 1 and 6 only.
- **`distribute_tls_server_certs`.** It is refused with the Google-managed certificate of the ALB. Remove it at the switch.
- **`real_ip_header`** (e.g. `CF-Connecting-IP`). It is refused with the ALB. See phase 3.
- **The certbot cloud function** (`certbot_cloud_function = true`). Keep it until the switch: nginx terminates TLS with its certificate behind the NLB. Behind the ALB, clients get the Google-managed certificate, and phase 6 removes the function. It is a first generation Cloud Function on `python310`, which GCP removes on 2027-04-04.
- **Database connections.** Each web instance runs gunicorn workers that hold database connections, and a rolling update runs the old and new web instances side by side. With the default `db-custom-1-3840` tier (100 connections), use `n4a-highcpu-1` web instances (1 vCPU, 2 GB), as in the rehearsal. Bigger web instances need more connections: raise the tier or `db_max_connections` first.
- **N4A in your region.** Check that the N4A machine types exist in the zones of the deployment (and in `web_mig_distribution_policy_zones` / `worker_mig_distribution_policy_zones`, if you set them):

  ```bash
  gcloud compute machine-types list --filter="name=n4a-standard-1" --format="value(zone)" | grep REGION
  ```

- **The firewall after the switch.** Behind the ALB, the load balancer reaches the web instances on TCP port 80, from the proxy-only subnet (`proxy_only_subnet_cidr`, phase 4) and from the Google health check ranges, `35.191.0.0/16` and `130.211.0.0/22`. The switch creates these two rules (`allow-alb-proxies` and `allow-alb-health-checks`, on the `web` network tag), and deletes the rules of the NLB (ports 80 and 443 from anywhere, health checks on port 8080). The other rules of the web instances do not change, and are still needed: port 8081 from the same health check ranges, for the autohealing of the instance group (`allow-web-mig-health-checks`), and ports 9900 to 9950 from the `monitoring` tag, for Prometheus (`allow-prometheus-scraping`). Check that nothing else in the network blocks them: a firewall policy of the organization or of a folder, or a VPC deny rule that takes precedence.

Have someone who can edit the Cloudflare zone of the FQDN available for phases 2, 4 and 5.

## Phase 0: build the arm64 images

Build the web, worker and monitoring arm64 images in your images project, from zentral-images `b9fd6f6`, which installs ztl_admin `0.1.224` (`ansible/group_vars/all.yml`), with `zentral_reference = v2026.5.29`. The `ztl_admin-0.1.224-py3-none-any.whl` wheel must be in your `GCP_ARTIFACTS_BUCKET`. To build only the GCP arm64 images:

```bash
packer build -only 'web.googlecompute.gcp-arm64,worker.googlecompute.gcp-arm64,monitoring.googlecompute.gcp-arm64' -var zentral_reference=v2026.5.29 packer/
```

Note the image names:

- built from a Zentral tag, the web and worker images are named `ztl-pinned-web-arm64-<time>` and `ztl-pinned-worker-arm64-<time>`, in the `ztl-pinned-*` families. The modules look up the `ztl-web-arm64` and `ztl-worker-arm64` families, so set `web_image` and `worker_image` to these image names in phase 1;
- the monitoring image is `ztl-monitoring-arm64-<time>`, in the `ztl-monitoring-arm64` family, which the module looks up. Pin it with `monitoring_image` if you pin the others.

`images_project` must name your images project, as it does today.

## Phase 1: upgrade apply

One apply moves the deployment to v0.3.0 on arm64, and issues the certificate of the ALB. The deployment stays behind the NLB.

### 1. Snapshot the monitoring data disks

The monitoring instance and its data disks are replaced, because a `pd-ssd` disk cannot become a Hyperdisk. Stop it and snapshot its two data disks. Monitoring is offline from here until the apply recreates the instance:

```bash
gcloud compute instances stop ztl-monitoring --zone ZONE
gcloud compute snapshots create ztl-monitoring-prometheus-data-20261204 --source-disk ztl-monitoring-prometheus-data --source-disk-zone ZONE
gcloud compute snapshots create ztl-monitoring-grafana-data-20261204 --source-disk ztl-monitoring-grafana-data --source-disk-zone ZONE
```

### 2. Edit the root module

1. **Module sources:** `?ref=v0.2.46` becomes `?ref=v0.3.0` on the `vpc`, `zentral` and `monitoring` modules (and `scheduled_api_calls`, if you use it).
2. **The Certificate Manager and Network Security APIs, in their own resources:**

   ```hcl
   # Not in the service list the modules depend on: a pending change there
   # makes Terraform plan to replace most of the deployment.

   # The certificate of the ALB
   resource "google_project_service" "certificate_manager" {
     service            = "certificatemanager.googleapis.com"
     disable_on_destroy = false
   }

   # The client certificates of the Authenticated Origin Pulls on the ALB (phase 5)
   resource "google_project_service" "network_security" {
     service            = "networksecurity.googleapis.com"
     disable_on_destroy = false
   }
   ```

   Do not add them to the `google_project_service` list that the modules have in `depends_on`. With a change pending on it, Terraform reads all the data sources of the modules at apply time, and plans to replace most of the deployment. The account that applies the root module needs `roles/certificatemanager.owner` and `roles/networksecurity.editor` (`modules/project` v0.3.0 gives both to `terraform-infra`). The Network Security API is only used with option C (phase 3), but enabling it now saves an apply later.
3. **Remove EK and Vault:** every `ek_*` and `vault_*` argument of the `zentral` module, `vault_image` included. In `modules/project`, remove `add_required_es_roles`, if it is set.
4. **arm64 machine types and images,** in the `zentral` module:

   ```hcl
   web_machine_type        = "n4a-highcpu-1"
   worker_machine_type     = "n4a-standard-1"
   monitoring_machine_type = "n4a-standard-1"

   web_image        = "ztl-pinned-web-arm64-<time>"    # your phase 0 images
   worker_image     = "ztl-pinned-worker-arm64-<time>"
   monitoring_image = "ztl-monitoring-arm64-<time>"
   ```

   If you set `crowdstrike_deb`, upload the arm64 Debian package of the Falcon sensor to the dist bucket, and point `crowdstrike_deb` to it: the amd64 package does not install on the new instances. If you set `xagt_deb_file` or `nessus_deb_file`, point them to the local arm64 Debian packages: these are paths on the machine that runs Terraform, and the module uploads the files to the dist bucket.

5. **The monitoring data disks from the snapshots:**

   ```hcl
   monitoring_prometheus_data_disk_snapshot = "ztl-monitoring-prometheus-data-20261204"
   monitoring_grafana_data_disk_snapshot    = "ztl-monitoring-grafana-data-20261204"
   ```

6. **The certificate of the ALB,** issued now so it is `ACTIVE` before the switch:

   ```hcl
   lb_certificate = "managed"
   ```

   and, in the root module:

   ```hcl
   output "lb_dns_authorization_record" {
     value = module.zentral.lb_dns_authorization_record
   }
   ```

7. **`moved.tf`,** next to the modules: the firewall rules of the NLB moved from `modules/vpc` to `modules/zentral`. Use the names of your modules if they are not `vpc` and `zentral`:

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

   Without them, the plan destroys the two rules and creates them again: the apply can fail, or cut the NLB traffic.

### 3. Plan and apply

```bash
terraform init -upgrade
terraform plan -out upgrade.tfplan
```

Commit the updated `.terraform.lock.hcl`: the google provider goes from `3.x` to `8.x`.

Check the plan:

- **moves:** the two firewall rules, and the resources that got a `count` (to their `[0]` instance). In the rehearsal: 40 moves;
- **in place:** the one-time `terraform_labels` migration of provider 5.0 on the web and worker instance templates, the monitoring instance and the buckets. These labels are already set in GCP: only the state changes;
- **replaced:** the web and worker instance templates (rolling updates, the old instances keep serving), and the monitoring instance, its boot disk and data disks, the data disks created from the snapshots;
- **created:** the two `google_project_service` resources, and the DNS authorization and the certificate of the ALB;
- **destroyed:** the Vault and EK resources that existed, and the Vault custom roles. GCP never deletes a KMS key ring: Terraform only removes the Vault auto-unseal key ring from the state.

In the rehearsal (no EK, no Vault instance, the Network Security API not yet in the root module): 8 to add, 6 to change, 10 to destroy. With it: 9 to add. Look closely at any other change, in particular to the Cloud SQL instance. Then:

```bash
terraform apply upgrade.tfplan
```

### 4. Check

- The web and worker managed instance groups are stable, with N4A instances:

  ```bash
  gcloud compute instance-groups managed list --filter="region:REGION"
  gcloud compute instances list --format="table(name,machineType.basename(),status)"
  ```

- The site answers through the NLB.
- The monitoring instance is up, Prometheus has its history (with a gap from the stop of the old instance), and Grafana has its dashboards. The new Grafana data disk is 4 GB (the Hyperdisk minimum), and ztl_admin `0.1.224` grows the 1 GB filesystem of the snapshot when it mounts the disk: `df -h /var/lib/grafana` shows about 4 GB.

## Phase 2: the DNS authorization of the certificate

Add the `lb_dns_authorization_record` output to the Cloudflare zone of the FQDN:

```bash
terraform output lb_dns_authorization_record
```

- type `CNAME`, with the name and the value of the output;
- **DNS only** (grey cloud), not proxied;
- the only record on that name.

Google Trust Services issues the certificate once it sees the record, and renews it as long as the record stays. Wait until it is `ACTIVE` (38 minutes in the rehearsal; it can take about an hour):

```bash
gcloud certificate-manager certificates describe ztl-web-certificate --location REGION --format 'value(managed.state)'
```

Recreate it (`terraform apply -replace='module.zentral.google_certificate_manager_certificate.web_managed[0]'`) only if it is `FAILED`, or still not `ACTIVE` after more than an hour.

## Phase 3: choose the Cloudflare option

The ALB terminates TLS and adds the client address to `X-Forwarded-For`. nginx only trusts that header from the proxy-only subnet and the address of the ALB, which the module adds to `set_real_ip_from`, and takes the last address it does not trust as the client. `real_ip_header` is refused.

### Option A: not proxied by Cloudflare (DNS only)

- `set_real_ip_from`: empty (the default);
- remove `real_ip_header`, if it is set;
- remove `origin_pull_ca_pem`, if it is set.

### Option B: proxied by Cloudflare

Cloudflare appends the client address to `X-Forwarded-For`, so nginx must also trust the Cloudflare ranges. Without them, it logs the Cloudflare edge addresses as the clients, and the rate limits apply per edge address: many users share one, and the login limit (10 requests per minute) returns 429s to real users.

```hcl
# https://www.cloudflare.com/ips-v4 and https://www.cloudflare.com/ips-v6
set_real_ip_from = [
  "173.245.48.0/20",
  # … all the Cloudflare ranges
]
# real_ip_header: removed (refused with the ALB)
```

IP addresses or CIDR blocks only, and not `/0`. A client cannot spoof its address: what it puts in `X-Forwarded-For` stays left of the address Cloudflare appends.

The Cloudflare SSL/TLS mode can be Full (strict): the Google-managed certificate is publicly trusted.

Without origin protection, anyone who knows the static IP address can reach the ALB directly and skip Cloudflare. For that, see option C, or a regional Cloud Armor policy that only allows the Cloudflare ranges (`lb_security_policy`). With Cloud Armor, other clients still complete the TLS handshake before the policy denies their requests.

### Option C: proxied by Cloudflare, with Authenticated Origin Pulls

Option B, plus the ALB requiring a client certificate from Cloudflare. Behind the ALB, nginx only gets HTTP: the HTTPS proxy of the ALB verifies the client certificates of `origin_pull_ca_pem`, with a server TLS policy (`REJECT_INVALID`) and a Certificate Manager trust config.

- Use **zone-level or per-hostname** Authenticated Origin Pulls **with your own client certificate**, uploaded to Cloudflare, and the CA that issued it in `origin_pull_ca_pem`. That is what we tested end to end: through Cloudflare the site works, and direct requests to the ALB address fail the TLS handshake.
- The global AOP certificate of Cloudflare, shared by all its customers, only proves that a request comes from the Cloudflare network: anyone can point a Cloudflare zone at your address. Do not use it.
- Google only accepts client certificates with the `clientAuth` extended key usage, and RSA 2048 to 4096 bit or ECDSA P-256 or P-384 keys.

If the deployment uses `origin_pull_ca_pem` with nginx today, with your own client certificate, **keep it at the switch** (phase 4). The switch apply creates the trust config and the server TLS policy with the HTTPS proxy, so the ALB checks client certificates from its first HTTPS request, and it never accepts direct HTTPS connections (port 80 only answers with a redirect to HTTPS). The Network Security API is enabled in phase 1. Before the window, check that your client certificate meets the Google requirements above:

```bash
openssl x509 -in client.pem -noout -text | grep -A1 -E 'Public Key Algorithm|Public-Key|ASN1 OID|NIST CURVE|Extended Key Usage'
```

It must show `rsaEncryption` with 2048 to 4096 bits, or `id-ecPublicKey` with `P-256` or `P-384`, and `TLS Web Client Authentication`.

We rehearsed Authenticated Origin Pulls only by adding them to a running ALB (phase 5), and we did not rehearse keeping them through the switch. Two things to know:

- on a running ALB, the ALB also rejected valid client certificates for about 40s after the apply. This may happen at the end of the switch too, and make the outage longer;
- if the trust config or the server TLS policy fails to create, the apply stops after it deleted the NLB forwarding rule, so nothing serves the address. Fix the error, or remove `origin_pull_ca_pem`, and apply again.

If `origin_pull_ca_pem` holds the CA of the global Cloudflare AOP certificate, or your client certificate does not meet the Google requirements, remove `origin_pull_ca_pem` at the switch, and set up your own certificate in phase 5.

Changing `set_real_ip_from` later only takes effect on new web instances: ztl_admin writes the nginx configuration at boot. The switch replaces the web instances, so set the option B and C ranges in the switch apply.

## Phase 4: switch to the ALB

**Plan a maintenance window.** The switch replaces the forwarding rule of the static IP address (the DNS records do not change). The service is down from the deletion of the NLB forwarding rule until the ALB serves the certificate. In the rehearsal:

| Elapsed | Event |
|---|---|
| 0:00 | Terraform deletes the NLB forwarding rule and the NLB firewall rules: requests time out |
| 0:25 → 1:45 | Terraform builds the ALB: web instance template, instance group update, backend service, URL map, HTTPS proxy. The web instances are replaced at the same time |
| 2:20 | The ALB forwarding rule exists on the same address |
| 2:30 → 3:45 | The address accepts connections, but the TLS handshake fails until the ALB serves the certificate |
| 3:45 | Steady 200s, with the Google Trust Services certificate |

The apply took 3m31s, and the outage lasted about 3m45s. The rehearsal switched without `origin_pull_ca_pem`: if you keep it, plan for about 40s more (see phase 3).

### 1. Edit the root module

In the `zentral` module:

```hcl
lb_type                = "ALB"
proxy_only_subnet_cidr = "10.0.2.0/23" # an unused range of the network, /26 or larger
```

and the phase 3 option:

- remove `real_ip_header`;
- `set_real_ip_from`: empty (option A), or the Cloudflare ranges (options B and C);
- `origin_pull_ca_pem`: keep it for option C with your own client certificate (see phase 3). Otherwise remove it, if it is set;
- remove `distribute_tls_server_certs`, if it is set.

`lb_certificate = "managed"` can stay: it is the default with the ALB.

### 2. Plan

```bash
terraform plan -out switch.tfplan
```

It must:

- replace `module.zentral.google_compute_forwarding_rule.web`, on the same address;
- replace the web instance template;
- create the proxy-only subnet, the backend service, its health check, the URL map, the HTTPS proxy, the HTTP redirect, the SSL policy and the `allow-alb-proxies` and `allow-alb-health-checks` firewall rules;
- with `origin_pull_ca_pem`: create the trust config and the server TLS policy, which the HTTPS proxy uses;
- destroy the target pool, its legacy health check and the two NLB firewall rules;
- create or update the project metadata items that ztl_admin reads: `zentral_lb_type`, `zentral_nginx_http_realip`, and `zentral_origin_pull_ca_pem` (`UNDEFINED` behind the ALB).

### 3. Apply, in the window

```bash
terraform apply switch.tfplan
```

Watch the site with a probe on a URL without rate limit, e.g. one request per second on `/`.

### 4. Check

- `https://FQDN` answers, with a certificate issued by Google Trust Services.
- The web instances are healthy in the backend service:

  ```bash
  gcloud compute backend-services get-health ztl-web-alb-backend-service --region REGION
  ```

- The nginx access log on a web instance shows the real client addresses, not addresses of the proxy-only subnet or of Cloudflare.
- With `origin_pull_ca_pem`: the site works through Cloudflare, and a direct request to the address of the ALB fails the TLS handshake (see phase 5, step 4).
- A new `terraform plan` shows no changes.

Web rolling updates behind the ALB lose no requests: v0.3.0 makes the instance group wait until the ALB health check sees the new instances. We measured no failed request in a web rolling update behind the ALB, with and without Cloudflare.

## Phase 5 (option C): Authenticated Origin Pulls on the ALB

This phase is for deployments that did not keep `origin_pull_ca_pem` at the switch: they had no Authenticated Origin Pulls before, they used the global Cloudflare certificate, or their client certificate did not meet the Google requirements (phase 3).

1. Check that the Network Security API is enabled (phase 1):

   ```bash
   gcloud services list --enabled --filter="name:networksecurity.googleapis.com"
   ```

2. Prepare the client certificate and its CA. A dedicated CA is best, because the ALB trusts every certificate it issues. Upload the client certificate and its key to Cloudflare (SSL/TLS → Origin Server → Authenticated Origin Pulls), per hostname for the FQDN or for the zone, and enable it.
3. Set the CA in the `zentral` module:

   ```hcl
   origin_pull_ca_pem = file("${path.module}/cfg/origin_pull_ca.pem")
   ```

   Plan: it creates the trust config and the server TLS policy, and updates the HTTPS proxy. In the rehearsal: 2 to add, 2 to change, no instance replaced. **For about 40s after the apply, the ALB also rejected valid client certificates:** do it in a quiet period.
4. Check: the site works through Cloudflare, and a direct request to the address of the ALB fails the TLS handshake:

   ```bash
   curl -sv --resolve FQDN:443:ALB_IP https://FQDN/ -o /dev/null
   ```

To turn it off, remove `origin_pull_ca_pem` and apply: the HTTPS proxy drops the policy before it is deleted.

## Phase 6: remove the certbot cloud function

Behind the ALB, nginx does not use the certbot certificate any more. Without the MDM app, Zentral only uses it to sign the Santa configuration profiles. Without a certificate, Zentral serves them unsigned.

If the MDM app is configured, set `distribute_tls_chain = false` in its `base.json` section first, and turn off the TLS certificates of the DEP enrollments: both read the certificate chain.

### 1. Edit the root module

- In the `zentral` module, remove `certbot_cloud_function = true` and `cloudflare_api_token`, and remove the `cloudflare_api_token` variable of the root module.
- Set `tls_cert`, `tls_chain` and `tls_privkey` to `"UNDEFINED"`, or delete the certificate files they read (`cfg/cert.pem`, `cfg/chain.pem` and `cfg/privkey.pem` in the example, which falls back to `"UNDEFINED"` without them). Otherwise step 3 writes the old private key back.

### 2. Plan and apply

```bash
terraform plan -out certbot.tfplan
```

It destroys 13 resources, and changes nothing else:

- the certbot Cloud Function, its Cloud Scheduler job, its Pub/Sub topic and `time_static.certbot_schedule_origin`;
- the certbot service account, its custom role and IAM binding, and its two IAM members on the `ztl-tls-privkey` secret;
- the Cloudflare API token secret, its version and its IAM member;
- `google_app_engine_application.certbot`: GCP cannot delete an App Engine application, so Terraform only removes it from the state. It stays in the project, without services, and costs nothing.

The plan no longer needs the Cloudflare API token. Then:

```bash
terraform apply certbot.tfplan
```

### 3. Clear the last certificate

Terraform does not manage the values certbot wrote: the certificate and its chain stay in the project metadata, and the private key in Secret Manager. Replace the metadata values with `UNDEFINED`, which ztl_admin treats as no value:

```bash
gcloud compute project-info add-metadata --metadata zentral_tls_cert=UNDEFINED,zentral_tls_chain=UNDEFINED
```

Have Terraform write a new version of the private key secret, `UNDEFINED`, from the step 1 values:

```bash
terraform apply -replace=module.zentral.google_secret_manager_secret_version.tls_privkey
```

It adds 1 resource and destroys 1: the version Terraform managed. Check that the latest version is `UNDEFINED`, then disable the versions certbot added, which hold the old private keys. Never disable the latest version, which Terraform manages:

```bash
gcloud secrets versions access latest --secret ztl-tls-privkey
gcloud secrets versions list ztl-tls-privkey
gcloud secrets versions disable VERSION --secret ztl-tls-privkey
```

### 4. Optional: replace the web and worker instances

ztl_admin writes the Zentral TLS settings only at boot, and its periodic TLS refresh skips an `UNDEFINED` key, leaving the files alone. So the running instances keep signing the Santa profiles with the last certificate until they are replaced, and with an expired certificate once it expires. The next rolling update, for example an image update, removes it. Behind the ALB, nginx does not use it. The new instances need ztl_admin `0.1.223` or later on the web images, which v0.3.0 already requires: older releases wait forever for the certificate.

To remove it now:

```bash
gcloud compute instance-groups managed rolling-action replace ztl-web-mig --region REGION
gcloud compute instance-groups managed rolling-action replace ztl-worker-mig --region REGION
```

The web rolling update loses no requests behind the ALB: in the rehearsal, all 216 probe requests answered, and both groups were stable after about 5 minutes.

### 5. Check

- The site works, with the Google-managed certificate.
- `terraform plan` shows no changes.
- After step 4, the setup log of the new web instances says "No TLS private key found, skip TLS configuration", and finishes without errors.
- `/home/zentral/conf/base.json` on a new instance has no `tls_fullchain` or `tls_privkey`.
- From a new instance, a Santa configuration profile downloads, unsigned. Zentral logs "Could not sign payload: missing tls privkey".
- Revoke the Cloudflare API token in Cloudflare, if nothing else uses it.
- Optionally, delete the `gcf-sources-PROJECT_NUMBER-REGION` bucket, which holds the source of the certbot function. The App Engine application and its empty `*.appspot.com` buckets stay.

## Phase 7: move the configuration to a config bucket

Without the certbot cloud function, the configuration can move from the project metadata to a GCS bucket, like the S3 config bucket on AWS. Every VM of the project can read the project metadata through the metadata server, without any IAM check. Only the service accounts of the deployment can read the bucket, besides the project owners, editors and viewers, through the default legacy bucket roles. The images must run ztl_admin `0.1.223` or later (phase 0).

### 1. Edit the root module

In the `zentral` module:

```hcl
config_bucket_enabled = true
```

Behind the ALB, `tls_cert` and `tls_chain` stay `"UNDEFINED"` (phase 6): the module then writes no certificate objects in the bucket.

### 2. Plan and apply

```bash
terraform plan -out config-bucket.tfplan
```

Without a ClickHouse instance, it plans 13 to add, 4 to change and 33 to destroy:

- it destroys the `zentral_*` project metadata items (31 in the rehearsal);
- it creates the `ztl-config-PROJECT` bucket, its IAM members, the `parameters.json` and `base.json` objects, and the `ztlWorkerGuestAttributes` role for the monitoring service account;
- it replaces the web and worker instance templates (a new startup script, with `--set-sd-config-bucket`), and updates their managed instance groups;
- it reduces the `ztlServiceDiscovery` role to `compute.instances.list`, for the monitoring service account only.

Nothing else changes. Then:

```bash
terraform apply config-bucket.tfplan
```

It took 7m28s in the rehearsal: GCP deletes the metadata items one at a time, about 11s each. The web and worker rolling updates start at the end of the apply, and lose no requests behind the ALB: all 464 probe requests answered, during the apply, the rolling updates and step 3.

### 3. Replace the monitoring instance

Right after the apply, replace the monitoring instance (and the ClickHouse instance, if there is one). It ignores the changes of its startup script, and can no longer read its configuration from the project metadata. Its data disks are kept:

```bash
terraform apply -replace='module.zentral.google_compute_instance.monitoring[0]'
```

The monitoring instance is down for about 1.5 minutes: Prometheus misses one scrape.

### 4. Check

- `terraform plan` shows no changes.
- The project metadata only has what is not Zentral's (e.g. `VmDnsSetting`, `enable-oslogin`):

  ```bash
  gcloud compute project-info describe --format='value(commonInstanceMetadata.items[].key)'
  ```

- The setup of the new instances finishes without errors ("Finished running startup scripts" in the serial console), and their startup script runs `ztl_admin … --set-sd-config-bucket …`.
- Prometheus scrapes the web and worker instances, and Grafana works.

## Phase 8: cleanup

- Remove the two `monitoring_*_data_disk_snapshot` variables (the plan shows no changes), then delete the snapshots:

  ```bash
  gcloud compute snapshots delete ztl-monitoring-prometheus-data-20261204 ztl-monitoring-grafana-data-20261204
  ```

- Keep the `lb_dns_authorization_record` CNAME in Cloudflare: Google needs it to renew the certificate.
- The old amd64 images are no longer used.
