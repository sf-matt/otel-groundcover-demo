data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
}

# Public subnets only, no NAT gateway: avoids ~$32/mo. Nodes get public IPs but
# the node security group (managed by the EKS module) allows no inbound from
# the internet. Fine for a demo; not a production network layout.
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.0"

  name                    = var.cluster_name
  cidr                    = "10.0.0.0/16"
  azs                     = local.azs
  public_subnets          = ["10.0.1.0/24", "10.0.2.0/24"]
  enable_nat_gateway      = false
  map_public_ip_on_launch = true

  public_subnet_tags = {
    "kubernetes.io/role/elb" = 1
  }
}

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.0"

  cluster_name    = var.cluster_name
  cluster_version = "1.31"

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.public_subnets

  cluster_endpoint_public_access       = true
  cluster_endpoint_public_access_cidrs = [var.api_access_cidr]

  # Grants the identity running terraform (your SSO role) cluster-admin.
  enable_cluster_creator_admin_permissions = true

  eks_managed_node_groups = {
    default = {
      ami_type       = "AL2023_x86_64_STANDARD"
      instance_types = [var.node_instance_type]
      min_size       = var.node_count
      max_size       = var.node_count
      desired_size   = var.node_count
    }
  }
}

# groundcover eBPF sensor (DaemonSet). Backend is groundcover's managed SaaS, so
# only the sensor runs in-cluster. Values follow groundcover's Helm install docs
# - verify key names against the current docs if the release fails.
resource "helm_release" "groundcover" {
  name             = "groundcover"
  namespace        = "groundcover"
  create_namespace = true
  repository       = "https://helm.groundcover.com"
  chart            = "groundcover"
  version          = var.groundcover_chart_version == "" ? null : var.groundcover_chart_version

  set_sensitive {
    name  = "global.groundcover_token"
    value = var.groundcover_ingestion_key
  }
  # Sensor-only: your backend is BYOC/SaaS, so don't deploy one in this cluster
  # (the default would try to run the whole backend and won't fit on 2 nodes).
  set {
    name  = "global.backend.enabled"
    value = "false"
  }
  set {
    name  = "clusterId"
    value = var.cluster_name
  }
  dynamic "set" {
    for_each = var.groundcover_ingress_site == "" ? [] : [var.groundcover_ingress_site]
    content {
      name  = "global.ingress.site"
      value = set.value
    }
  }
  set {
    name  = "env"
    value = "eks-demo"
  }

  depends_on = [module.eks]
}

resource "helm_release" "argocd" {
  name             = "argocd"
  namespace        = "argocd"
  create_namespace = true
  repository       = "https://argoproj.github.io/argo-helm"
  chart            = "argo-cd"
  version          = var.argocd_chart_version == "" ? null : var.argocd_chart_version

  depends_on = [module.eks]
}
