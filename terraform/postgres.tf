# ── What is PersistentVolume (PV)? ────────────────────────────
# Kubernetes pods are ephemeral (temporary).
# If the PostgreSQL pod restarts → ALL DATA IS LOST!
# A PersistentVolume (PV) is storage that survives pod restarts.
# Think of it like a hard drive connected to the pod.

# ── PersistentVolume ──────────────────────────────────────────
# The actual storage resource on the node.
resource "kubernetes_persistent_volume" "postgres_pv" {
  metadata {
    name   = "postgres-pv"
    labels = { type = "local", app = "postgres", managed-by = "terraform" }
  }

  spec {
    # How much storage to allocate
    capacity = { storage = var.pg_storage }

    # ReadWriteOnce = only ONE pod can mount this at a time
    # (correct for databases — you don't want two DBs writing!)
    access_modes       = ["ReadWriteOnce"]

    # Retain = keep the data even if the PVC is deleted
    # (important for production — prevents accidental data loss)
    persistent_volume_reclaim_policy = "Retain"

    storage_class_name = "standard"

    # Where on the Minikube host node to store the data
    persistent_volume_source {
      host_path {
        path = "/mnt/data/postgres"
        type = "DirectoryOrCreate"
      }
    }
  }
}

# ── PersistentVolumeClaim ────────────────────────────────────
# A PVC is a "request" for storage.
# The pod says "I need 5Gi of storage" via a PVC.
# Kubernetes matches it to an available PV.
resource "kubernetes_persistent_volume_claim" "postgres_pvc" {
  metadata {
    name      = "postgres-pvc"
    namespace = kubernetes_namespace.app.metadata[0].name
    labels    = { app = "postgres", managed-by = "terraform" }
  }

  spec {
    access_modes = ["ReadWriteOnce"]

    resources {
      requests = { storage = var.pg_storage }
    }

    storage_class_name = "standard"

    # Bind to our specific PV above
    volume_name = kubernetes_persistent_volume.postgres_pv.metadata[0].name
  }

  # Wait for PV to be ready before creating PVC
  depends_on = [kubernetes_persistent_volume.postgres_pv]
}

# ── PostgreSQL Deployment ────────────────────────────────────
# replicas = 1 for databases!
# Running 2 PostgreSQL instances without clustering
# would corrupt the data (both write to the same files).
resource "kubernetes_deployment" "postgres" {
  metadata {
    name      = "postgres"
    namespace = kubernetes_namespace.app.metadata[0].name
    labels    = { app = "postgres", managed-by = "terraform" }
  }

  spec {
    replicas = 1  # ALWAYS 1 for unclustered databases!

    selector {
      match_labels = { app = "postgres" }
    }

    # Recreate strategy: stop old pod, start new one.
    # Safe for databases because only one pod should access data.
    strategy { type = "Recreate" }

    template {
      metadata {
        labels = { app = "postgres" }
      }

      spec {
        container {
          name  = "postgres"
          image = "postgres:15-alpine"
          port  { container_port = 5432 }

          # Read database credentials from our Secret
          env {
            name  = "POSTGRES_DB"
            value = var.db_name
          }
          env {
            name  = "POSTGRES_USER"
            value = var.db_user
          }
          env {
            name = "POSTGRES_PASSWORD"
            value_from {
              secret_key_ref {
                name = kubernetes_secret.db_secret.metadata[0].name
                key  = "POSTGRES_PASSWORD"
              }
            }
          }

          # Mount our persistent storage
          volume_mount {
            name       = "postgres-storage"
            mount_path = "/var/lib/postgresql/data"
          }

          resources {
            requests = { memory = "256Mi", cpu = "250m" }
            limits   = { memory = "512Mi", cpu = "500m" }
          }

          # Check PostgreSQL is ready to accept connections
          liveness_probe {
            exec {
              command = ["pg_isready", "-U", var.db_user,
                         "-d", var.db_name]
            }
            initial_delay_seconds = 30
            period_seconds        = 15
          }

          readiness_probe {
            exec {
              command = ["pg_isready", "-U", var.db_user,
                         "-d", var.db_name]
            }
            initial_delay_seconds = 15
            period_seconds        = 10
          }
        }

        # Connect the volume mount above to our PVC
        volume {
          name = "postgres-storage"
          persistent_volume_claim {
            claim_name = kubernetes_persistent_volume_claim.postgres_pvc.metadata[0].name
          }
        }
      }
    }
  }

  # Wait for PostgreSQL to be running before creating the app
  wait_for_rollout = true
  timeouts { create = "5m"; update = "5m" }
}

# ── PostgreSQL Service ───────────────────────────────────────
# ClusterIP = only accessible INSIDE the cluster.
# PostgreSQL should NEVER be exposed to the internet!
# Our app pods reach it via "postgres-svc:5432"
resource "kubernetes_service" "postgres" {
  metadata {
    name      = "postgres-svc"
    namespace = kubernetes_namespace.app.metadata[0].name
    labels    = { app = "postgres", managed-by = "terraform" }
  }

  spec {
    selector = { app = "postgres" }
    port {
      port        = 5432
      target_port = 5432
    }
    type = "ClusterIP"  # internal only!
  }
}
