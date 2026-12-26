# ------------------------------------------------------------------------------
# Cloudflare DNS & Security Management for swapwithus.com
# ------------------------------------------------------------------------------

# ------------------------------------------------------------------------------
# Managed DNS Records
# ------------------------------------------------------------------------------

# 1. Apex Domain (@ / swapwithus.com)
resource "cloudflare_record" "root" {
  zone_id = var.cloudflare_zone_id
  name    = var.domain_name
  content = var.web_app_ip
  type    = "A"
  proxied = true # Orange Cloud 🟠 (Cloudflare CDN, WAF, DDoS Protection)
}


# 2. Subdomain WWW (www.swapwithus.com)
resource "cloudflare_record" "www" {
  zone_id = var.cloudflare_zone_id
  name    = "www"
  content = var.web_app_ip
  type    = "A"
  proxied = true # Orange Cloud 🟠
}

# 3. Subdomain CDN (cdn.swapwithus.com -> Cloudflare Worker Proxy)
resource "cloudflare_record" "cdn" {
  zone_id = var.cloudflare_zone_id
  name    = "cdn"
  content = var.web_app_ip
  type    = "A"
  proxied = true # Orange Cloud 🟠 (Handled by Cloudflare Worker swapwithus-gcs-proxy)
}

# ------------------------------------------------------------------------------
# Email sent by Firebase Auth (password reset, email verification) from
# noreply@swapwithus.com instead of noreply@swapwithus-project.firebaseapp.com,
# which Yahoo dropped (2026-12-26). Values come from Firebase console ->
# Authentication -> Templates -> Customize domain. Must be DNS only (not proxied).
#
# SPF is NOT here: swapwithus.com already has one SPF record (Cloudflare Email
# Routing, made outside Terraform). A domain may have only one, so Firebase's
# include:_spf.firebasemail.com is merged into that record instead.
# ------------------------------------------------------------------------------

# Proves to Firebase that we own the domain
resource "cloudflare_record" "firebase_domain_verification" {
  zone_id = var.cloudflare_zone_id
  name    = var.domain_name
  content = "firebase=swapwithus-project"
  type    = "TXT"
  proxied = false
}

# DKIM: lets Yahoo, Gmail and Outlook check that mail from swapwithus.com was signed by Firebase
resource "cloudflare_record" "firebase_dkim1" {
  zone_id = var.cloudflare_zone_id
  name    = "firebase1._domainkey"
  content = "mail-swapwithus-com.dkim1._domainkey.firebasemail.com"
  type    = "CNAME"
  proxied = false
}

resource "cloudflare_record" "firebase_dkim2" {
  zone_id = var.cloudflare_zone_id
  name    = "firebase2._domainkey"
  content = "mail-swapwithus-com.dkim2._domainkey.firebasemail.com"
  type    = "CNAME"
  proxied = false
}

# ------------------------------------------------------------------------------
# Cloudflare Worker: Authenticated Private GCS Proxy
# ------------------------------------------------------------------------------

resource "cloudflare_workers_script" "gcs_proxy" {
  account_id = var.cloudflare_account_id
  name       = "swapwithus-gcs-proxy"
  content    = file("${path.module}/worker.js")
  module     = true
}

# Route cdn.swapwithus.com/* to the Cloudflare Worker
resource "cloudflare_workers_route" "cdn_route" {
  zone_id     = var.cloudflare_zone_id
  pattern     = "cdn.swapwithus.com/*"
  script_name = cloudflare_workers_script.gcs_proxy.name
}

# Environment Secret: GCS HMAC Access Key
resource "cloudflare_workers_secret" "gcs_access_key" {
  account_id  = var.cloudflare_account_id
  name        = "GCS_ACCESS_KEY"
  script_name = cloudflare_workers_script.gcs_proxy.name
  secret_text = google_storage_hmac_key.storage_service_hmac.access_id
}

# Environment Secret: GCS HMAC Secret Key
resource "cloudflare_workers_secret" "gcs_secret_key" {
  account_id  = var.cloudflare_account_id
  name        = "GCS_SECRET_KEY"
  script_name = cloudflare_workers_script.gcs_proxy.name
  secret_text = google_storage_hmac_key.storage_service_hmac.secret
}

# Environment Secret: GCS Bucket Name
resource "cloudflare_workers_secret" "gcs_bucket_name" {
  account_id  = var.cloudflare_account_id
  name        = "GCS_BUCKET_NAME"
  script_name = cloudflare_workers_script.gcs_proxy.name
  secret_text = var.storage_bucket_name
}

# ------------------------------------------------------------------------------
# Security: Cloudflare Rate Limiting Ruleset (Free Tier: 10s Window)
# ------------------------------------------------------------------------------

resource "cloudflare_ruleset" "rate_limiting" {
  zone_id     = var.cloudflare_zone_id
  name        = "swapwithus-rate-limiting"
  description = "Rate limiting rules for API endpoints"
  kind        = "zone"
  phase       = "http_ratelimit"

  # Single Rule for API Endpoints (Max 20 requests per 10s per IP = 120/min)
  rules {
    action      = "block"
    description = "Rate limit API endpoints to 20 requests per 10 seconds per IP"
    expression  = "(http.request.uri.path wildcard \"/api/*\")"

    ratelimit {
      characteristics     = ["ip.src", "cf.colo.id"]
      period              = 10
      requests_per_period = 20
      mitigation_timeout  = 10
    }


  }
}







# ------------------------------------------------------------------------------
# Cloudflare Web Analytics (free, no cookies, no consent banner needed)
# auto_install injects the beacon at the edge for proxied hostnames, so the
# frontend needs no script tag. Its Content Security Policy must allow
# static.cloudflareinsights.com (script) and cloudflareinsights.com (connect).
# ------------------------------------------------------------------------------
resource "cloudflare_web_analytics_site" "swapwithus" {
  account_id   = var.cloudflare_account_id
  zone_tag     = var.cloudflare_zone_id
  auto_install = true
}
