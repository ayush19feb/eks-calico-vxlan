# Environment Configuration
env = "dev"

# Cluster Configuration
cluster_name                          = "my-cluster"
cluster_version                       = "1.35"
cluster_endpoint_public_access        = false
cluster_additional_security_group_ids = ["sg-0placeholder000000"]

# Network Configuration

region             = "us-east-1"
vpc_id             = "vpc-0placeholder000000"
vpc_cidr           = "10.215.64.0/22"
private_subnet_ids = ["subnet-0placeholder00001", "subnet-0placeholder00002"]

# EKS Node Groups
eks_managed_node_groups = {
  generalworkload-v5 = {
    min_size       = 2
    max_size       = 4
    desired_size   = 2
    instance_types = ["m5.large"]
    capacity_type  = "ON_DEMAND"
    disk_size      = 50
    ebs_optimized  = true
    ami_type       = "AL2023_x86_64_STANDARD" # Amazon Linux 2023
    iam_role_additional_policies = {
      ssm_access        = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
      cloudwatch_access = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
      service_role_ssm  = "arn:aws:iam::aws:policy/service-role/AmazonEC2RoleforSSM"
      default_policy    = "arn:aws:iam::aws:policy/AmazonSSMManagedEC2InstanceDefaultPolicy"
    }
  }
}

# EKS Access Control
eks_access_entries = {
  admin = {
    user_arn = ["arn:aws:iam::123456789012:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_AdministratorAccess_049e0f5f5dc2fc8d"]
  }
}

# Storage Configuration
efs_file_system_id = "fs-000af71af8e0370bc"
efs_name           = "my-app-dev"

# Application Configuration
namespace = "app-dev"

# ALB Configuration
alb_sg_name = "app-alb-ingress-sg"

# Container Registry Configuration (ECR managed separately)
# Note: ECR repositories are managed outside of this module

# EKS Addons Configuration
coredns_config = {
  replicaCount = 1
}

# Cluster Logging
cluster_enabled_log_types = ["audit"]

# Security Group Rules (empty for now)
cluster_security_group_additional_rules = {}

# Tagging
common_tags = {
  environment  = "dev"
  managed_by   = "terraform"
  project      = "my-app"
  createdby    = "admin@example.com"
  jira         = "co-31043"
  cc_exception = "true"
}