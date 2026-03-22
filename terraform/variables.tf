# Environment Configuration
variable "env" {
  type        = string
  description = "Environment name (dev, staging, prod)"
}

# Cluster Configuration
variable "cluster_name" {
  type        = string
  description = "Name of the EKS cluster"
}

variable "cluster_version" {
  type        = string
  description = "Kubernetes version to use for the EKS cluster"
}

variable "cluster_endpoint_public_access" {
  type        = bool
  default     = false
  description = "Whether the Amazon EKS public API server endpoint is enabled"
}

variable "cluster_additional_security_group_ids" {
  type        = list(string)
  description = "List of additional security group IDs to attach to the EKS cluster"
}

# Network Configuration
variable "region" {
  type        = string
  default     = "us-east-1"
  description = "AWS region where resources will be created"
}

variable "vpc_id" {
  type        = string
  description = "VPC ID where the cluster and workers will be deployed"
}

variable "vpc_cidr" {
  type        = string
  description = "VPC CIDR block"
}

variable "private_subnet_ids" {
  type        = list(string)
  description = "List of private subnet IDs for the EKS cluster"
}

# Node Groups
variable "eks_managed_node_groups" {
  type        = any
  description = "Map of EKS managed node group definitions to create"
}

# Access Control
variable "eks_access_entries" {
  type        = any
  description = "Map of access entries for the EKS cluster"
}

# Storage Configuration
variable "efs_file_system_id" {
  type        = string
  description = "EFS file system ID to use for persistent storage"
}

variable "efs_name" {
  type        = string
  description = "Name for the EFS file system"
}

# Application Configuration
variable "namespace" {
  type        = string
  description = "Kubernetes namespace for application deployment"
}

# ALB Configuration
variable "alb_sg_name" {
  type        = string
  description = "Name for the ALB security group"
}

# Container Registry Configuration (ECR managed separately)
# Note: ECR repositories are managed outside of this module

# Addons Configuration
variable "coredns_config" {
  type        = any
  description = "Configuration for CoreDNS addon"
}

# Logging
variable "cluster_enabled_log_types" {
  type        = list(string)
  description = "List of control plane logging to enable"
}

# Security Group Rules
variable "cluster_security_group_additional_rules" {
  type        = any
  description = "Map of additional security group rules to add to the cluster security group"
}

# Tagging
variable "common_tags" {
  type        = map(string)
  description = "Common tags to apply to all resources"
}