provider "hcloud" {}

locals {
  k3s_version = "v1.37.3+k3s1"

  k3s_cas = toset(["server-ca", "client-ca", "request-header-ca", "etcd/peer-ca", "etcd/server-ca"])
  k3s_tls = "/var/lib/rancher/k3s/server/tls"
}

resource "tls_private_key" "k3s_ca" {
  for_each    = local.k3s_cas
  algorithm   = "ECDSA"
  ecdsa_curve = "P256"
}

resource "tls_self_signed_cert" "k3s_ca" {
  for_each              = local.k3s_cas
  private_key_pem       = tls_private_key.k3s_ca[each.key].private_key_pem
  is_ca_certificate     = true
  validity_period_hours = 87600
  allowed_uses          = ["cert_signing", "crl_signing", "digital_signature", "key_encipherment"]

  subject {
    common_name = "lume-k3s-${replace(each.key, "/", "-")}"
  }
}

resource "tls_private_key" "k3s_service_account" {
  algorithm = "RSA"
  rsa_bits  = 2048
}

resource "tls_private_key" "k3s_admin" {
  algorithm   = "ECDSA"
  ecdsa_curve = "P256"
}

resource "tls_cert_request" "k3s_admin" {
  private_key_pem = tls_private_key.k3s_admin.private_key_pem

  subject {
    common_name  = "lume-terraform"
    organization = "system:masters"
  }
}

resource "tls_locally_signed_cert" "k3s_admin" {
  cert_request_pem      = tls_cert_request.k3s_admin.cert_request_pem
  ca_private_key_pem    = tls_private_key.k3s_ca["client-ca"].private_key_pem
  ca_cert_pem           = tls_self_signed_cert.k3s_ca["client-ca"].cert_pem
  validity_period_hours = 8760
  early_renewal_hours   = 720
  allowed_uses          = ["client_auth", "digital_signature", "key_encipherment"]
}

locals {
  k3s_files = concat(
    [for ca in local.k3s_cas : {
      path        = "${local.k3s_tls}/${ca}.crt"
      content     = tls_self_signed_cert.k3s_ca[ca].cert_pem
      permissions = "0644"
    }],
    [for ca in local.k3s_cas : {
      path        = "${local.k3s_tls}/${ca}.key"
      content     = tls_private_key.k3s_ca[ca].private_key_pem
      permissions = "0600"
    }],
    [{
      path        = "${local.k3s_tls}/service.key"
      content     = tls_private_key.k3s_service_account.private_key_pem
      permissions = "0600"
    }],
  )

  k3s_install = "curl -sfL https://raw.githubusercontent.com/k3s-io/k3s/${urlencode(local.k3s_version)}/install.sh | INSTALL_K3S_VERSION='${local.k3s_version}' sh -s - server --disable traefik --disable servicelb"
}

resource "hcloud_ssh_key" "admin" {
  name       = "lume-admin"
  public_key = var.admin_ssh_public_key
}

resource "hcloud_firewall" "lume" {
  name = "lume-firewall"

  rule {
    description = "The Kubernetes API, from anywhere"
    direction   = "in"
    protocol    = "tcp"
    port        = "6443"
    source_ips  = ["0.0.0.0/0", "::/0"]
  }
}

resource "hcloud_server" "lume" {
  name               = "lume-server"
  server_type        = "cax21"
  image              = "ubuntu-24.04"
  location           = "fsn1"
  ssh_keys           = [hcloud_ssh_key.admin.id]
  firewall_ids       = [hcloud_firewall.lume.id]
  backups            = false
  delete_protection  = true
  rebuild_protection = true

  public_net {
    ipv4_enabled = true
    ipv6_enabled = true
  }

  user_data = "#cloud-config\n${yamlencode({
    write_files = local.k3s_files
    runcmd      = [["sh", "-c", local.k3s_install]]
  })}"

  lifecycle {
    ignore_changes = [user_data, image, ssh_keys]
  }
}

output "kubeconfig" {
  description = "A kubeconfig for the Hetzner cluster, as Terraform's admin client certificate"
  sensitive   = true
  value = yamlencode({
    apiVersion        = "v1"
    kind              = "Config"
    "current-context" = "lume"
    clusters = [{
      name = "lume"
      cluster = {
        server                       = "https://${hcloud_server.lume.ipv4_address}:6443"
        "certificate-authority-data" = base64encode(tls_self_signed_cert.k3s_ca["server-ca"].cert_pem)
      }
    }]
    users = [{
      name = "lume-terraform"
      user = {
        "client-certificate-data" = base64encode(tls_locally_signed_cert.k3s_admin.cert_pem)
        "client-key-data"         = base64encode(tls_private_key.k3s_admin.private_key_pem)
      }
    }]
    contexts = [{
      name    = "lume"
      context = { cluster = "lume", user = "lume-terraform" }
    }]
  })
}
