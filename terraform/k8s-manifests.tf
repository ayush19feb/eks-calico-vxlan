# Kubernetes manifest deployment
# This will apply manifests from eks-manifest/dev/ after EKS cluster is ready

# Create namespace
resource "kubernetes_namespace" "app" {
  depends_on = [module.eks.cluster_name]

  metadata {
    name = "app-dev"

    labels = {
      environment = "dev"
      managed_by  = "terraform"
      project     = local.project
    }
  }
}

# Create service account with EKS Pod Identity
resource "kubernetes_service_account" "app_sa" {
  depends_on = [kubernetes_namespace.app]

  metadata {
    name      = "eks-app-sa"
    namespace = kubernetes_namespace.app.metadata[0].name

    annotations = {
      "eks.amazonaws.com/role-arn" = "arn:aws:iam::${local.account_id}:role/eks_app_sa"
    }

    labels = {
      environment = local.env
      managed_by  = "terraform"
      project     = local.project
    }
  }
}

# Create EFS StorageClass
resource "kubernetes_storage_class" "efs_sc" {
  depends_on = [module.eks.cluster_name]

  metadata {
    name = "efs-sc"

    labels = {
      environment = local.env
      managed_by  = "terraform"
      project     = local.project
    }
  }

  storage_provisioner    = "efs.csi.aws.com"
  reclaim_policy         = "Delete"
  volume_binding_mode    = "Immediate"
  allow_volume_expansion = true

  parameters = {
    provisioningMode = "efs-ap"
    fileSystemId     = data.aws_efs_file_system.efs.id
    directoryPerms   = "700"
    gidRangeStart    = "1000"
    gidRangeEnd      = "2000"
  }

  mount_options = ["tls"]
}

# Apply metrics server using kubectl (multi-document YAML)

# Local provisioner for applying remaining manifests using kubectl
resource "null_resource" "apply_k8s_manifests" {
  depends_on = [
    module.eks.cluster_name,
    kubernetes_namespace.app,
    kubernetes_service_account.app_sa,
    kubernetes_storage_class.efs_sc
  ]

  triggers = {
    cluster_name     = module.eks.cluster_name
    cluster_endpoint = module.eks.cluster_endpoint
    cluster_version  = module.eks.cluster_version
    region           = local.region
    manifest_hash    = filemd5("${path.module}/../eks-manifest/dev/deploy.sh")
  }

  # Configure kubectl for the EKS cluster
  provisioner "local-exec" {
    command = <<-EOT
      set -e

      # Configure kubectl (no --profile, uses instance role/env credentials)
      aws eks update-kubeconfig --region ${local.region} --name ${module.eks.cluster_name}

      # Apply metrics server
      if [ -f "${path.module}/../eks-manifest/dev/metrics-server.yaml" ]; then
        kubectl apply -f ${path.module}/../eks-manifest/dev/metrics-server.yaml
      fi

      # Apply EBS storage class
      if [ -f "${path.module}/../eks-manifest/dev/ebs-storage-class.yml" ]; then
        kubectl apply -f ${path.module}/../eks-manifest/dev/ebs-storage-class.yml
      fi

      # Apply PVC if it exists
      if [ -f "${path.module}/../eks-manifest/dev/pvc.yml" ]; then
        kubectl apply -f ${path.module}/../eks-manifest/dev/pvc.yml
      fi

      # Wait for resources to be ready
      kubectl wait --for=condition=ready --timeout=300s namespace/${kubernetes_namespace.app.metadata[0].name} || true

      echo "Kubernetes manifests applied successfully"
    EOT

    environment = {
      AWS_DEFAULT_REGION = local.region
    }
  }

  # Cleanup on destroy
  provisioner "local-exec" {
    when    = destroy
    command = <<-EOT
      # Configure kubectl (no --profile, uses instance role/env credentials)
      aws eks update-kubeconfig --region ${self.triggers.region} --name ${self.triggers.cluster_name} || true
      
      # Clean up resources if cluster still exists
      kubectl delete -f ${path.module}/../eks-manifest/dev/pvc.yml || true
      kubectl delete -f ${path.module}/../eks-manifest/dev/ebs-storage-class.yml || true
      
      echo "Kubernetes manifests cleaned up"
    EOT

    on_failure = continue
  }
}

# Note: eks_app_sa IAM role should already exist
# We reference it in the service account annotation but don't create it here

# Note: Outputs moved to centralized outputs.tf file