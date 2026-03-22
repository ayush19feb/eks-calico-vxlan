module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.37"

  # Updated for latest stable version 20.x
  cluster_name                           = local.cluster_name
  cluster_version                        = var.cluster_version
  cluster_enabled_log_types              = var.cluster_enabled_log_types
  cloudwatch_log_group_retention_in_days = 30
  cluster_endpoint_public_access         = var.cluster_endpoint_public_access
  cluster_additional_security_group_ids  = var.cluster_additional_security_group_ids

  # Skip OIDC thumbprint fetch — AWS manages it automatically
  # Prevents data.tls_certificate failure in private VPCs without internet access
  include_oidc_root_ca_thumbprint = false

  # KMS key configuration - match existing cluster (ignore encryption changes)
  create_kms_key            = false
  cluster_encryption_config = []

  # Updated addons with latest syntax
  cluster_addons = {
    coredns = {
      most_recent                 = true
      resolve_conflicts_on_create = "OVERWRITE"
      configuration_values        = jsonencode(var.coredns_config)
    }
    kube-proxy = {
      most_recent = true
    }
    aws-efs-csi-driver = {
      most_recent = true
    }
    eks-pod-identity-agent = {
      most_recent = true
    }
  }

  vpc_id     = local.vpc_id
  subnet_ids = local.private_subnet_ids

  eks_managed_node_group_defaults = {
    # Modern instance types and configuration
    ami_type       = "AL2023_x86_64_STANDARD" # Amazon Linux 2023
    instance_types = ["m5.large"]
    capacity_type  = "ON_DEMAND"

    # AL2023 uses nodeadm (not bootstrap.sh) — configure max-pods for Calico overlay
    cloudinit_pre_nodeadm = [
      {
        content_type = "application/node.eks.aws"
        content      = <<-NODECONFIG
          ---
          apiVersion: node.eks.aws/v1alpha1
          kind: NodeConfig
          spec:
            kubelet:
              config:
                maxPods: 110
        NODECONFIG
      }
    ]
  }

  eks_managed_node_groups = var.eks_managed_node_groups

  cluster_security_group_additional_rules = var.cluster_security_group_additional_rules

  enable_cluster_creator_admin_permissions = false

  access_entries = {
    for k in local.eks_access_entries : k.username => {
      kubernetes_groups = []
      principal_arn     = k.username
      policy_associations = {
        single = {
          policy_arn = k.access_policy
          access_scope = {
            type = "cluster"
          }
        }
      }
    }
  }
  tags = local.default_tags
}

resource "aws_security_group_rule" "allow_alb_to_nodes" {
  depends_on               = [aws_security_group.alb]
  type                     = "ingress"
  from_port                = 0
  to_port                  = 0
  protocol                 = "-1"
  source_security_group_id = aws_security_group.alb.id
  security_group_id        = module.eks.node_security_group_id
  description              = "Allow all traffic from ALB to worker nodes"
}

# Allow cluster security group to access nodes on application ports
# This enables ALB ingress controller to access pods running on nodes
resource "aws_security_group_rule" "allow_cluster_to_nodes_app_ports" {
  type                     = "ingress"
  from_port                = 8000
  to_port                  = 8080
  protocol                 = "tcp"
  source_security_group_id = module.eks.cluster_security_group_id
  security_group_id        = module.eks.node_security_group_id
  description              = "Allow cluster security group to access nodes on application ports 8000-8080"
}

# Allow additional cluster security group to access nodes
# Note: This covers the primary cluster security group used by ALB ingress controller
resource "aws_security_group_rule" "allow_cluster_primary_to_nodes_app_ports" {
  type                     = "ingress"
  from_port                = 8000
  to_port                  = 8080
  protocol                 = "tcp"
  source_security_group_id = module.eks.cluster_primary_security_group_id
  security_group_id        = module.eks.node_security_group_id
  description              = "Allow cluster primary security group to access nodes on application ports 8000-8080"
}