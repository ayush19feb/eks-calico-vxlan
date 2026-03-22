# Additional EKS components: ALB Ingress Controller, Metrics Server, Cluster Autoscaler

# AWS Load Balancer Controller (already configured via alb-ingress-controller.tf)

# Cluster Autoscaler
resource "helm_release" "cluster_autoscaler" {
  depends_on = [module.eks.cluster_name]

  name       = "cluster-autoscaler"
  repository = "https://kubernetes.github.io/autoscaler"
  chart      = "cluster-autoscaler"
  version    = "9.53.0"
  namespace  = "kube-system"

  values = [
    yamlencode({
      autoDiscovery = {
        clusterName = module.eks.cluster_name
      }
      awsRegion = local.region
      rbac = {
        create = true
        serviceAccount = {
          name = "cluster-autoscaler"
          annotations = {
            "eks.amazonaws.com/role-arn" = aws_iam_role.cluster_autoscaler.arn
          }
        }
      }
      nodeSelector = {
        "kubernetes.io/os" = "linux"
      }
      extraArgs = {
        scale-down-delay-after-add = "2m"
        scale-down-unneeded-time   = "2m"
      }
    })
  ]
}

# IAM role for Cluster Autoscaler
resource "aws_iam_role" "cluster_autoscaler" {
  name = "cluster-autoscaler-${module.eks.cluster_name}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Federated = module.eks.oidc_provider_arn
        }
        Action = "sts:AssumeRoleWithWebIdentity"
        Condition = {
          StringEquals = {
            "${module.eks.oidc_provider}:sub" = "system:serviceaccount:kube-system:cluster-autoscaler"
            "${module.eks.oidc_provider}:aud" = "sts.amazonaws.com"
          }
        }
      }
    ]
  })

  tags = local.default_tags
}

# IAM policy for Cluster Autoscaler
resource "aws_iam_role_policy" "cluster_autoscaler" {
  name = "cluster-autoscaler-policy"
  role = aws_iam_role.cluster_autoscaler.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "autoscaling:DescribeAutoScalingGroups",
          "autoscaling:DescribeAutoScalingInstances",
          "autoscaling:DescribeLaunchConfigurations",
          "autoscaling:DescribeTags",
          "autoscaling:SetDesiredCapacity",
          "autoscaling:TerminateInstanceInAutoScalingGroup",
          "ec2:DescribeLaunchTemplateVersions"
        ]
        Resource = "*"
      }
    ]
  })
}

# Create PersistentVolume and PersistentVolumeClaim for app-dev namespace
resource "kubernetes_persistent_volume" "efs_pv" {
  depends_on = [kubernetes_namespace.app, kubernetes_storage_class.efs_sc]

  metadata {
    name = "efs-pv"

    labels = {
      environment = "dev"
      managed_by  = "terraform"
      project     = local.project
    }
  }

  spec {
    capacity = {
      storage = "20Gi"
    }

    access_modes                     = ["ReadWriteMany"]
    persistent_volume_reclaim_policy = "Delete"
    storage_class_name               = kubernetes_storage_class.efs_sc.metadata[0].name

    persistent_volume_source {
      csi {
        driver        = "efs.csi.aws.com"
        volume_handle = "${data.aws_efs_file_system.efs.id}::${local.region}"
      }
    }
  }
}

resource "kubernetes_persistent_volume_claim" "efs_pvc" {
  depends_on = [kubernetes_persistent_volume.efs_pv]

  metadata {
    name      = "efs-pvc"
    namespace = kubernetes_namespace.app.metadata[0].name

    labels = {
      environment = "dev"
      managed_by  = "terraform"
      project     = local.project
    }
  }

  spec {
    access_modes       = ["ReadWriteMany"]
    storage_class_name = kubernetes_storage_class.efs_sc.metadata[0].name

    resources {
      requests = {
        storage = "20Gi"
      }
    }

    volume_name = kubernetes_persistent_volume.efs_pv.metadata[0].name
  }
}

# Note: Outputs moved to centralized outputs.tf file