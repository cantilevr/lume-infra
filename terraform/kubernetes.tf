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
