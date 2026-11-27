provider "cloudflare" {}

data "cloudflare_zone" "lume" {
  filter = {
    name = "lumeserve.com"
  }
}

data "cloudflare_ip_ranges" "cloudflare" {}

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

resource "cloudflare_dns_record" "api" {
  zone_id = local.zone_id
  name    = "api.lumeserve.com"
  type    = "A"
  content = digitalocean_loadbalancer.lume.ip
  proxied = true
  ttl     = 1
}

resource "tls_private_key" "origin" {
  algorithm = "RSA"
  rsa_bits  = 2048
}

resource "tls_cert_request" "origin" {
  private_key_pem = tls_private_key.origin.private_key_pem

  subject {
    common_name = "lumeserve.com"
  }
}

resource "cloudflare_origin_ca_certificate" "lume" {
  csr                = tls_cert_request.origin.cert_request_pem
  hostnames          = ["*.lumeserve.com", "lumeserve.com"]
  request_type       = "origin-rsa"
  requested_validity = 5475
}
