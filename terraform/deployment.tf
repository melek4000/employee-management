# ── Application Deployment ───────────────────────────────────
resource "kubernetes_deployment" "app" {
  metadata {
    name      = var.app_name
    namespace = kubernetes_namespace.app.metadata[0].name
    labels    = { app = var.app_name, managed-by = "terraform" }
    annotations = {
      "prometheus.io/scrape" = "true"
      "prometheus.io/port"   = "3000"
      "prometheus.io/path"   = "/metrics"
    }
  }

  spec {
    replicas = var.app_replicas

    selector {
      match_labels = { app = var.app_name }
    }

    # Rolling update = replace pods one at a time.
    # Users experience ZERO downtime during deployments!
    strategy {
      type = "RollingUpdate"
      rolling_update {
        max_surge       = "1"
        max_unavailable = "0"
      }
    }

    template {
      metadata {
        labels = { app = var.app_name, version = var.image_tag }
        annotations = {
          "prometheus.io/scrape" = "true"
          "prometheus.io/port"   = "3000"
          "prometheus.io/path"   = "/metrics"
          "deploy-version"       = var.image_tag
        }
      }

      spec {

        # initContainer runs BEFORE the main app container starts.
        # Here we wait until PostgreSQL is ready to accept connections.
        # Without this, the app starts and crashes because DB is not ready.
        init_container {
          name    = "wait-for-postgres"
          image   = "busybox:1.36"
          command = ["sh", "-c",
            "until nc -z postgres-svc 5432; do echo 'Waiting for PostgreSQL...'; sleep 3; done; echo 'PostgreSQL is ready!'"]
        }

        container {
          name              = var.app_name
          image             = "${var.app_name}:${var.image_tag}"
          image_pull_policy = "Never"  # use locally loaded image

          port { container_port = 3000 }

          # Load non-sensitive config from ConfigMap
          env_from {
            config_map_ref {
              name = kubernetes_config_map.app_config.metadata[0].name
            }
          }

          # Load DB password from Secret
          env {
            name = "DB_PASSWORD"
            value_from {
              secret_key_ref {
                name = kubernetes_secret.db_secret.metadata[0].name
                key  = "DB_PASSWORD"
              }
            }
          }

          # Resource requests = minimum guaranteed to the pod
          # Resource limits   = maximum the pod can use
          resources {
            requests = { memory = "128Mi", cpu = "100m" }
            limits   = { memory = "256Mi", cpu = "300m" }
          }

          # Kubernetes restarts pod if /health fails 3x in a row
          liveness_probe {
            http_get { path = "/health"; port = 3000 }
            initial_delay_seconds = 20
            period_seconds        = 15
            failure_threshold     = 3
          }

          # Pod is excluded from load balancer if /health fails
          readiness_probe {
            http_get { path = "/health"; port = 3000 }
            initial_delay_seconds = 10
            period_seconds        = 10
          }
        }

        # Wait for connections to drain before stopping pod
        termination_grace_period_seconds = 30
      }
    }
  }

  # Terraform waits for rollout to complete before finishing
  wait_for_rollout = true
  timeouts { create = "5m"; update = "5m" }

  # Always create app AFTER PostgreSQL is running
  depends_on = [kubernetes_deployment.postgres]
}

# ── Horizontal Pod Autoscaler (HPA) ─────────────────────────
# What is HPA?
# HPA automatically scales the number of pods based on load.
# Example: 10 users → 2 pods. 1000 users → 8 pods. Quiet time → 2 pods.
# This is one of the most powerful K8s features!
resource "kubernetes_horizontal_pod_autoscaler_v2" "app" {
  metadata {
    name      = "${var.app_name}-hpa"
    namespace = kubernetes_namespace.app.metadata[0].name
    labels    = { managed-by = "terraform" }
  }

  spec {
    # Which deployment to auto-scale
    scale_target_ref {
      api_version = "apps/v1"
      kind        = "Deployment"
      name        = kubernetes_deployment.app.metadata[0].name
    }

    min_replicas = var.hpa_min  # never go below 2 pods
    max_replicas = var.hpa_max  # never go above 10 pods

    metric {
      type = "Resource"
      resource {
        name = "cpu"
        target {
          type                = "Utilization"
          # If average CPU across all pods > 70% → add pods
          # If average CPU < 70% → remove pods (down to min)
          average_utilization = var.hpa_cpu_pct
        }
      }
    }
  }
}
