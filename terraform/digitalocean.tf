provider "digitalocean" {}

locals {
  region = "ams3"

  load_balancer_name = "lume-lb"
}

data "digitalocean_kubernetes_versions" "current" {
  version_prefix = "1.37."
}

resource "digitalocean_kubernetes_cluster" "lume" {
  name          = "lume-cluster"
  region        = local.region
  version       = data.digitalocean_kubernetes_versions.current.latest_version
  auto_upgrade  = true
  surge_upgrade = true

  node_pool {
    name       = "lume-pool"
    size       = "s-2vcpu-4gb"
    node_count = 1
  }

  # DigitalOcean applies patch releases itself; a minor upgrade changes the prefix above.
  lifecycle {
    ignore_changes = [version]
  }
}

resource "digitalocean_database_cluster" "lume" {
  name                 = "lume-db"
  engine               = "pg"
  version              = "18"
  size                 = "db-s-1vcpu-1gb"
  region               = local.region
  node_count           = 1
  private_network_uuid = digitalocean_kubernetes_cluster.lume.vpc_uuid
}

resource "digitalocean_database_db" "lume" {
  cluster_id = digitalocean_database_cluster.lume.id
  name       = "lume"
}

resource "digitalocean_database_user" "owner" {
  cluster_id = digitalocean_database_cluster.lume.id
  name       = "lume_owner"

  lifecycle {
    ignore_changes = [settings]
  }
}

resource "digitalocean_database_user" "app" {
  cluster_id = digitalocean_database_cluster.lume.id
  name       = "lume_app"

  lifecycle {
    ignore_changes = [settings]
  }
}

resource "digitalocean_database_firewall" "lume" {
  cluster_id = digitalocean_database_cluster.lume.id

  rule {
    type  = "k8s"
    value = digitalocean_kubernetes_cluster.lume.id
  }
}

resource "digitalocean_loadbalancer" "lume" {
  name      = local.load_balancer_name
  region    = local.region
  vpc_uuid  = digitalocean_kubernetes_cluster.lume.vpc_uuid
  size_unit = 1

  forwarding_rule {
    entry_port      = 443
    entry_protocol  = "tcp"
    target_port     = 443
    target_protocol = "tcp"
  }

  lifecycle {
    ignore_changes = [
      name,
      forwarding_rule,
      healthcheck,
      sticky_sessions,
      droplet_ids,
      droplet_tag,
      enable_proxy_protocol,
      enable_backend_keepalive,
      http_idle_timeout_seconds,
      redirect_http_to_https,
      disable_lets_encrypt_dns_records,
      firewall,
    ]
  }
}
