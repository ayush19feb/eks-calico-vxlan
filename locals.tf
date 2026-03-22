data "aws_eks_cluster_auth" "eks" {
  name = module.eks.cluster_name
}

locals {
  # Use variables directly instead of complex lookup structure
  cluster_name       = var.cluster_name
  region            = var.region
  env               = var.env
  vpc_id            = var.vpc_id
  vpc_cidr          = var.vpc_cidr
  private_subnet_ids = var.private_subnet_ids

  # EKS Access Entries
  eks_access_entries = flatten([
    for k, v in var.eks_access_entries : [
      for s in v.user_arn : {
        username      = s
        access_policy = lookup(local.eks_access_policy, k)
        group         = k
      }
    ]
  ])

  eks_access_policy = {
    viewer = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSViewPolicy"
    admin  = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
  }

  # Project and tagging
  project    = "my-app"
  account_id = data.aws_caller_identity.current.account_id
  
  default_tags = merge(
    var.common_tags,
    {
      Name = "${var.cluster_name}-${var.env}"
    }
  )
}