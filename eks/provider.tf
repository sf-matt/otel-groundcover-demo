terraform {
  required_version = ">= 1.5"
  required_providers {
    aws  = { source = "hashicorp/aws", version = "~> 5.0" }
    helm = { source = "hashicorp/helm", version = "~> 2.12" }
  }
}

# Auth: `saml2aws login` then `export AWS_PROFILE=dev-se` (see README).
provider "aws" {
  region = var.aws_region
}

# The helm/kubernetes providers authenticate to the cluster created below via
# a short-lived token from the AWS CLI, so no kubeconfig needs to exist first.
locals {
  exec_args = ["eks", "get-token", "--cluster-name", module.eks.cluster_name, "--region", var.aws_region]
}

provider "helm" {
  kubernetes {
    host                   = module.eks.cluster_endpoint
    cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority_data)
    exec {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = local.exec_args
    }
  }
}
