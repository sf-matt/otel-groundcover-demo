variable "aws_region" {
  description = "AWS region to deploy into"
  type        = string
  default     = "us-west-1"
}

variable "cluster_name" {
  description = "EKS cluster name; also used as the groundcover clusterId"
  type        = string
  default     = "otel-gc-demo"
}

variable "node_instance_type" {
  description = "Node instance type. t3.medium x2 is the practical minimum for sensor + Argo CD + app."
  type        = string
  default     = "t3.medium"
}

variable "node_count" {
  description = "Number of worker nodes"
  type        = number
  default     = 2
}

variable "groundcover_ingestion_key" {
  description = "groundcover Sensor-type ingestion key (Settings > Access > Ingestion Keys; NOT an API key) - set via terraform.tfvars (gitignored), never committed"
  type        = string
  sensitive   = true
}

variable "groundcover_chart_version" {
  description = "groundcover Helm chart version; empty = latest. Pin once it works."
  type        = string
  default     = ""
}

variable "argocd_chart_version" {
  description = "argo-cd Helm chart version; empty = latest. Pin once it works."
  type        = string
  default     = ""
}

variable "api_access_cidr" {
  description = "CIDR allowed to reach the EKS public API endpoint (your IP as x.x.x.x/32)"
  type        = string
}

variable "groundcover_ingress_site" {
  description = "BYOC only: your backend endpoint, shown on the Ingestion Keys tab in groundcover. Leave empty for groundcover SaaS."
  type        = string
  default     = ""
}
