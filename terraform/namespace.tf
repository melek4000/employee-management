# ── Namespace ────────────────────────────────────────────────
# A namespace is like a folder that groups all resources
# for our application. Keeps EMS separate from monitoring.
resource "kubernetes_namespace" "app" {
  metadata {
    name = var.namespace
    labels = {
      app         = var.app_name
      environment = var.environment
      managed-by  = "terraform"
    }
  }
}

# ── Secret ───────────────────────────────────────────────────
# Secrets store sensitive data (passwords, API keys).
# They are base64-encoded in Kubernetes (NOT encrypted in Minikube,
# but encrypted at rest in production clusters).
# Never put passwords in ConfigMaps!
resource "kubernetes_secret" "db_secret" {
  metadata {
    name      = "db-secret"
    namespace = kubernetes_namespace.app.metadata[0].name
    labels    = { app = var.app_name }
  }

  type = "Opaque"

  # Kubernetes automatically base64-encodes these values
  data = {
    POSTGRES_PASSWORD = var.db_password
    DB_PASSWORD       = var.db_password
  }
}

# ── ConfigMap ─────────────────────────────────────────────────
# ConfigMaps store non-sensitive configuration.
# Pods read these as environment variables at startup.
resource "kubernetes_config_map" "app_config" {
  metadata {
    name      = "${var.app_name}-config"
    namespace = kubernetes_namespace.app.metadata[0].name
    labels    = { app = var.app_name, managed-by = "terraform" }
  }

  data = {
    NODE_ENV    = var.environment
    APP_VERSION = var.image_tag
    PORT        = "3000"
    # Points to PostgreSQL service DNS name inside K8s cluster
    DB_HOST     = "postgres-svc"
    DB_PORT     = "5432"
    DB_NAME     = var.db_name
    DB_USER     = var.db_user
  }
}
