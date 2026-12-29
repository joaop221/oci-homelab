terraform {
  required_version = ">= 1.5.0"

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = ">= 6.0.0, < 11.0.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = ">= 2.12.0, < 4.0.0"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = ">= 2.0.0, < 3.0.0"
    }
  }
}

provider "oci" {
  region = var.region
}

provider "kubernetes" {
  config_path = var.deploy_addons ? pathexpand(var.kubeconfig_path) : null
}

provider "helm" {
  kubernetes = {
    config_path = var.deploy_addons ? pathexpand(var.kubeconfig_path) : null
  }
}
