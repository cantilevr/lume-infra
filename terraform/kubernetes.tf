provider "kubernetes" {
  host                   = digitalocean_kubernetes_cluster.lume.endpoint
  token                  = digitalocean_kubernetes_cluster.lume.kube_config[0].token
  cluster_ca_certificate = base64decode(digitalocean_kubernetes_cluster.lume.kube_config[0].cluster_ca_certificate)
}

resource "kubernetes_namespace_v1" "lume" {
  metadata {
    name = "lume"
  }
}

resource "kubernetes_namespace_v1" "traefik" {
  metadata {
    name = "traefik"
  }
}

resource "kubernetes_namespace_v1" "monitoring" {
  metadata {
    name = "monitoring"
  }
}

resource "kubernetes_secret_v1" "lume_api" {
  metadata {
    name      = "lume-api-terraform"
    namespace = kubernetes_namespace_v1.lume.metadata[0].name
  }

  data = {
    SPRING_DATASOURCE_USERNAME = digitalocean_database_user.app.name
    SPRING_DATASOURCE_PASSWORD = digitalocean_database_user.app.password
    SPRING_FLYWAY_USER         = digitalocean_database_user.owner.name
    SPRING_FLYWAY_PASSWORD     = digitalocean_database_user.owner.password
    SENTRY_DSN                 = sentry_key.api.dsn["public"]
    LUME_FILES_ACCESSKEYID     = cloudflare_account_token.files.id
    LUME_FILES_SECRETACCESSKEY = sha256(cloudflare_account_token.files.value)
  }
}

resource "kubernetes_secret_v1" "db_admin" {
  metadata {
    name      = "lume-db-admin"
    namespace = kubernetes_namespace_v1.lume.metadata[0].name
  }

  data = {
    PGHOST     = digitalocean_database_cluster.lume.private_host
    PGPORT     = tostring(digitalocean_database_cluster.lume.port)
    PGDATABASE = digitalocean_database_db.lume.name
    PGUSER     = digitalocean_database_cluster.lume.user
    PGPASSWORD = digitalocean_database_cluster.lume.password
    PGSSLMODE  = "require"
  }
}

resource "kubernetes_secret_v1" "origin_cert" {
  metadata {
    name      = "origin-cert"
    namespace = kubernetes_namespace_v1.traefik.metadata[0].name
  }

  type = "kubernetes.io/tls"

  data = {
    "tls.crt" = cloudflare_origin_ca_certificate.lume.certificate
    "tls.key" = tls_private_key.origin.private_key_pem
  }
}

resource "kubernetes_service_v1" "traefik" {
  metadata {
    name      = "traefik"
    namespace = kubernetes_namespace_v1.traefik.metadata[0].name
    annotations = {
      "kubernetes.digitalocean.com/load-balancer-id"    = digitalocean_loadbalancer.lume.id
      "service.beta.kubernetes.io/do-loadbalancer-name" = local.load_balancer_name
    }
  }

  spec {
    type = "LoadBalancer"
    load_balancer_source_ranges = concat(
      data.cloudflare_ip_ranges.cloudflare.ipv4_cidrs,
      data.cloudflare_ip_ranges.cloudflare.ipv6_cidrs,
    )
    selector = {
      "app.kubernetes.io/name"     = "traefik"
      "app.kubernetes.io/instance" = "traefik-traefik"
    }

    port {
      name        = "websecure"
      port        = 443
      target_port = "websecure"
      protocol    = "TCP"
    }
  }

  wait_for_load_balancer = false

  lifecycle {
    ignore_changes = [metadata[0].annotations["service.beta.kubernetes.io/do-loadbalancer-type"]]
  }
}
