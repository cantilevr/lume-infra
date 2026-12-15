provider "kubernetes" {
  host                   = "https://${hcloud_server.lume.ipv4_address}:6443"
  cluster_ca_certificate = tls_self_signed_cert.k3s_ca["server-ca"].cert_pem
  client_certificate     = tls_locally_signed_cert.k3s_admin.cert_pem
  client_key             = tls_private_key.k3s_admin.private_key_pem
}

resource "kubernetes_namespace_v1" "lume" {
  metadata {
    name = "lume"
  }
}

resource "kubernetes_namespace_v1" "monitoring" {
  metadata {
    name = "monitoring"
  }
}

resource "kubernetes_namespace_v1" "cloudflared" {
  metadata {
    name = "cloudflared"
  }
}

resource "kubernetes_secret_v1" "cloudflared_token" {
  metadata {
    name      = "cloudflared-token"
    namespace = kubernetes_namespace_v1.cloudflared.metadata[0].name
  }

  data = {
    token = data.cloudflare_zero_trust_tunnel_cloudflared_token.lume.token
  }
}

resource "kubernetes_secret_v1" "grafana_cloud" {
  metadata {
    name      = "grafana-cloud"
    namespace = kubernetes_namespace_v1.monitoring.metadata[0].name
  }

  data = {
    prometheus_url  = data.grafana_cloud_stack.lume.prometheus_remote_write_endpoint
    prometheus_user = data.grafana_cloud_stack.lume.prometheus_user_id
    loki_url        = "${data.grafana_cloud_stack.lume.logs_url}/loki/api/v1/push"
    loki_user       = data.grafana_cloud_stack.lume.logs_user_id
    otlp_url        = "${data.grafana_cloud_stack.lume.otlp_url}/otlp"
    otlp_user       = data.grafana_cloud_stack.lume.id
    token           = grafana_cloud_access_policy_token.alloy.token
  }
}

resource "random_password" "db_owner" {
  length  = 32
  special = false
}

resource "random_password" "db_app" {
  length  = 32
  special = false
}

locals {
  db_owner = "lume_owner"
  db_app   = "lume_app"
}

resource "kubernetes_secret_v1" "db_owner" {
  metadata {
    name      = "lume-db-owner"
    namespace = kubernetes_namespace_v1.lume.metadata[0].name
    labels = {
      "cnpg.io/reload" = "true"
    }
  }

  type = "kubernetes.io/basic-auth"

  data = {
    username = local.db_owner
    password = random_password.db_owner.result
  }
}

resource "kubernetes_secret_v1" "db_app" {
  metadata {
    name      = "lume-db-lume-app"
    namespace = kubernetes_namespace_v1.lume.metadata[0].name
    labels = {
      "cnpg.io/reload" = "true"
    }
  }

  type = "kubernetes.io/basic-auth"

  data = {
    username = local.db_app
    password = random_password.db_app.result
  }
}

resource "kubernetes_secret_v1" "db_backups" {
  metadata {
    name      = "lume-db-backups"
    namespace = kubernetes_namespace_v1.lume.metadata[0].name
  }

  data = {
    ACCESS_KEY_ID     = cloudflare_account_token.db_backups.id
    ACCESS_SECRET_KEY = sha256(cloudflare_account_token.db_backups.value)
    REGION            = "auto"
  }
}

resource "kubernetes_secret_v1" "lume_api" {
  metadata {
    name      = "lume-api-terraform"
    namespace = kubernetes_namespace_v1.lume.metadata[0].name
  }

  data = {
    SPRING_DATASOURCE_USERNAME = local.db_app
    SPRING_DATASOURCE_PASSWORD = random_password.db_app.result
    SPRING_FLYWAY_USER         = local.db_owner
    SPRING_FLYWAY_PASSWORD     = random_password.db_owner.result
    SENTRY_DSN                 = sentry_key.api.dsn["public"]
    LUME_FILES_ACCESSKEYID     = cloudflare_account_token.files.id
    LUME_FILES_SECRETACCESSKEY = sha256(cloudflare_account_token.files.value)
  }
}

resource "kubernetes_secret_v1" "lume_cellar" {
  metadata {
    name      = "lume-cellar-terraform"
    namespace = kubernetes_namespace_v1.lume.metadata[0].name
  }

  data = {
    SENTRY_DSN = sentry_key.cellar.dsn["public"]
  }
}
