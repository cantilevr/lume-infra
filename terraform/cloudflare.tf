provider "cloudflare" {}

# The zone was made by hand when lumeserve.com's nameservers moved to Cloudflare; Terraform reads it.
data "cloudflare_zone" "lume" {
  filter = {
    name = "lumeserve.com"
  }
}

locals {
  zone_id = data.cloudflare_zone.lume.zone_id
}

resource "cloudflare_zone_setting" "ssl" {
  zone_id    = local.zone_id
  setting_id = "ssl"
  value      = "strict"
}

resource "cloudflare_zone_setting" "always_use_https" {
  zone_id    = local.zone_id
  setting_id = "always_use_https"
  value      = "on"
}

resource "cloudflare_zone_setting" "min_tls_version" {
  zone_id    = local.zone_id
  setting_id = "min_tls_version"
  value      = "1.2"
}

# Resend's records, sending as no-reply@lumeserve.com. Their values are in resend.auto.tfvars.

resource "cloudflare_dns_record" "resend_send" {
  zone_id = local.zone_id
  name    = "send.lumeserve.com"
  type    = "CNAME"
  content = var.resend_send
  proxied = false
  ttl     = 1
}

resource "cloudflare_dns_record" "resend_rsend" {
  zone_id = local.zone_id
  name    = "rsend.lumeserve.com"
  type    = "CNAME"
  content = var.resend_rsend
  proxied = false
  ttl     = 1
}

resource "cloudflare_dns_record" "resend_dkim" {
  zone_id = local.zone_id
  name    = "resend._domainkey.lumeserve.com"
  type    = "TXT"
  content = "\"${var.resend_dkim}\""
  ttl     = 1
}

resource "cloudflare_dns_record" "dmarc" {
  zone_id = local.zone_id
  name    = "_dmarc.lumeserve.com"
  type    = "TXT"
  content = "\"v=DMARC1; p=none;\""
  ttl     = 1
}
