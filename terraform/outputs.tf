# Outputs are printed after terraform apply
# and available via: terraform output <name>
output "namespace"        { value = kubernetes_namespace.app.metadata[0].name }
output "app_deployment"   { value = kubernetes_deployment.app.metadata[0].name }
output "postgres_pv"      { value = kubernetes_persistent_volume.postgres_pv.metadata[0].name }
output "postgres_pvc"     { value = kubernetes_persistent_volume_claim.postgres_pvc.metadata[0].name }
output "node_port"        { value = var.node_port }
output "image_deployed"   { value = "${var.app_name}:${var.image_tag}" }
output "hpa_min_max"      { value = "${var.hpa_min} - ${var.hpa_max} pods" }
output "pg_storage"       { value = var.pg_storage }
