# Service = stable network endpoint for our pods.
# Pods have random IPs that change when they restart.
# Service always has the same IP and port — like a receptionist
# who always answers the same phone number.
resource "kubernetes_service" "app" {
  metadata {
    name      = "${var.app_name}-svc"
    namespace = kubernetes_namespace.app.metadata[0].name
    labels    = { app = var.app_name, managed-by = "terraform" }
  }

  spec {
    selector = { app = var.app_name }

    port {
      name        = "http"
      port        = 80
      target_port = 3000
      node_port   = var.node_port  # 31500 — accessible from outside
    }

    # NodePort = accessible from outside the cluster
    # via http://minikubeIP:31500
    type = "NodePort"
  }
}
