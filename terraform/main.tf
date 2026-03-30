# What is this file?
# Terraform is Infrastructure as Code (IaC).
# We describe WHAT we want (namespace, deployment, database)
# and Terraform figures out HOW to create/update/delete it.

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.23"
    }
  }

  # State file = Terraform's memory of what it created.
  # "local" means stored in a file on disk.
  # In production: use S3 or GitLab-managed state.
  backend "local" {
    path = "terraform.tfstate"
  }
}

# Connect Terraform to our Minikube cluster
provider "kubernetes" {
  config_path    = "~/.kube/config"
  config_context = "minikube"
}
