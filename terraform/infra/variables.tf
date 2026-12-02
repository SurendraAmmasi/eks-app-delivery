variable "name" {
  description = "Name prefix for every resource"
  type        = string
  default     = "eks-app-delivery"
}

variable "region" {
  description = "AWS region (ap-south-1 is Mumbai, closest to Chennai)"
  type        = string
  default     = "ap-south-1"
}

variable "vpc_cidr" {
  type    = string
  default = "10.20.0.0/16"
}

variable "kubernetes_version" {
  description = "EKS Kubernetes version. Check the EKS docs for currently supported versions."
  type        = string
  default     = "1.34"
}

variable "node_instance_types" {
  description = "Several similar types improve Spot availability"
  type        = list(string)
  default     = ["t3.medium", "t3a.medium"]
}

variable "node_capacity_type" {
  description = "SPOT is about 70% cheaper; switch to ON_DEMAND for stability"
  type        = string
  default     = "SPOT"
}

variable "node_desired_size" {
  type    = number
  default = 2
}

variable "github_repository" {
  description = "GitHub repo allowed to deploy, as owner/name, e.g. surendra/eks-app-delivery"
  type        = string
}

variable "app_namespace" {
  description = "Namespace the CI role can deploy into"
  type        = string
  default     = "pulse"
}
