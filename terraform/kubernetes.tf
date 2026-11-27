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
