# Variables make our Terraform code reusable.
# Change these values to deploy to different environments.
# Override with: terraform apply -var="image_tag=abc123"

variable "app_name"      { default = "employee-management" }
variable "namespace"     { default = "ems-app" }
variable "image_tag"     { default = "1.0.0" }
variable "app_replicas"  { default = 2 }
variable "node_port"     { default = 31500 }
variable "environment"   { default = "production" }

# PostgreSQL settings
variable "db_name"       { default = "ems_db" }
variable "db_user"       { default = "ems_user" }
variable "db_password"   { default = "EmsSecure2026!" }

# PersistentVolume size for PostgreSQL data
variable "pg_storage"    { default = "5Gi" }

# HPA scaling limits
variable "hpa_min"       { default = 2 }
variable "hpa_max"       { default = 10 }
variable "hpa_cpu_pct"   { default = 70 }
