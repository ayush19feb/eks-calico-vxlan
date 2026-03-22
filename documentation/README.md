# EKS Cluster Infrastructure - Archiver Project

## Overview
This folder contains the complete infrastructure as code for the Archiver project's EKS cluster deployment, including all necessary components for a production-ready Kubernetes environment.

## 🏗 Architecture

```
EKS Cluster (my-cluster)
├── Kubernetes 1.33 (Latest)
├── Amazon Linux 2023 Nodes
├── Managed Node Groups (SPOT instances)
├── Private Subnets Only
└── Multiple AZ Deployment
```

## 📁 Folder Structure

```
eks-cluster/
├── README.md                     # This documentation
├── TROUBLESHOOTING.md            # Common issues and solutions
├── DEPLOYMENT.md                 # Deployment instructions
├── 
├── Core Configuration
├── ├── provider.tf               # Terraform providers and backend
├── ├── versions.tf               # Provider version constraints
├── ├── variables.tf              # Input variables
├── ├── locals.tf                 # Local values and data sources
├── ├── outputs.tf                # Output values and references
├── └── dev.tfvars               # Development environment variables
├── 
├── EKS Components
├── ├── eks.tf                   # Main EKS cluster configuration
├── ├── alb-ingress-controller.tf # AWS Load Balancer Controller
├── ├── additional-components.tf  # Cluster Autoscaler & utilities
├── └── k8s-manifests.tf         # Kubernetes resources deployment
├── 
├── Supporting Resources
├── ├── efs.tf                   # Elastic File System
├── ├── iam.tf                   # IAM roles and policies
├── └── security-groups.tf       # Network security rules
├── 
├── Note: ECR repositories are managed separately
```

## 🚀 Quick Start

### Prerequisites
- AWS CLI configured with appropriate permissions
- Terraform >= 1.5
- kubectl installed
- Helm >= 3.0

### Deployment
```bash
# Initialize Terraform
terraform init

# Plan deployment
terraform plan -var-file=dev.tfvars

# Deploy infrastructure  
terraform apply -var-file=dev.tfvars -auto-approve

# Configure kubectl
aws eks update-kubeconfig --region us-east-1 --name my-cluster
```

## 🔧 Components Deployed

### Core EKS Cluster
- **EKS Version**: 1.33 (latest available)
- **Node AMI**: Amazon Linux 2023
- **Node Types**: m5n.xlarge (SPOT instances)
- **Auto Scaling**: 1-4 nodes per AZ
- **Pod Identity**: Modern AWS authentication

### EKS Addons
- ✅ **CoreDNS**: Cluster DNS resolution
- ✅ **VPC-CNI**: Container networking interface  
- ✅ **Kube-proxy**: Kubernetes network proxy
- ✅ **EFS CSI Driver**: Persistent storage driver
- ✅ **Pod Identity Agent**: AWS authentication

### Additional Controllers
- ✅ **AWS Load Balancer Controller**: ALB/NLB integration
- ✅ **Cluster Autoscaler**: Automatic node scaling
- ✅ **Metrics Server**: Resource usage metrics
- ✅ **EFS Storage Classes**: Persistent volume support

### Security & Networking  
- ✅ **Private cluster endpoint** (no public access)
- ✅ **Security groups** with least privilege
- ✅ **IAM roles** with IRSA/Pod Identity
- ✅ **KMS encryption** for cluster resources

## 🔐 Security Features

### Network Security
- Private subnets only for worker nodes
- Cluster endpoint is private (VPC access only)
- Security groups with minimal required access
- NACLs for additional network-level protection

### Identity & Access Management
- Pod Identity (modern replacement for IRSA)
- Least privilege IAM roles for all components
- Service accounts with proper role bindings
- Admin access via SSO roles only

### Data Protection
- KMS encryption for EBS volumes and secrets
- EFS encryption in transit and at rest
- Container image scanning via ECR

## 📊 Monitoring & Observability

### Built-in Components
- **CloudWatch Logs**: EKS audit logs
- **Metrics Server**: Pod/node resource metrics
- **Container Insights**: Advanced monitoring (configurable)

### Available Integrations
- Prometheus & Grafana (can be added)
- AWS X-Ray tracing (can be configured)
- Fluent Bit log aggregation (can be deployed)

## 🗂 Storage Configuration

### EFS Integration
- **File System**: `fs-000af71af8e0370bc`
- **Storage Class**: `efs-sc`
- **Access Mode**: ReadWriteMany
- **Namespace**: `app-dev`

### Persistent Volumes
- **PV**: `efs-pv` (20Gi capacity)
- **PVC**: `app-dev/efs-pvc`
- **Mount Options**: TLS encryption

## 🌐 Application Deployment

### Target Namespace
```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: app-dev
  labels:
    environment: dev
    managed_by: terraform
    project: my-app
```

### Storage Usage
```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: app-storage
  namespace: app-dev
spec:
  accessModes:
    - ReadWriteMany
  resources:
    requests:
      storage: 10Gi
  storageClassName: efs-sc
```

## 🔄 Maintenance & Updates

### Cluster Updates
```bash
# Update cluster version in dev.tfvars
cluster_version = "1.34"  # When available

# Apply update
terraform plan -var-file=dev.tfvars
terraform apply -var-file=dev.tfvars
```

### Node Group Updates
- Updates are handled automatically via managed node groups
- Rolling updates with zero downtime
- Spot instance replacement is automated

### Addon Updates
- EKS addons update automatically to compatible versions
- Helm charts can be updated via terraform apply
- Monitor addon versions in AWS console

## 📈 Scaling

### Automatic Scaling
- **Cluster Autoscaler**: Scales nodes based on pod demand
- **HPA**: Horizontal Pod Autoscaler (with metrics server)
- **VPA**: Vertical Pod Autoscaler (can be installed)

### Manual Scaling
```bash
# Scale node group
aws eks update-nodegroup-config \
  --cluster-name my-cluster \
  --nodegroup-name generalworkload-v4 \
  --scaling-config minSize=2,maxSize=6,desiredSize=3
```

## 🔧 Configuration Management

### Environment Variables
All environment-specific settings are in `dev.tfvars`:
- VPC and subnet configurations
- Instance types and scaling parameters  
- EKS version and addon configurations
- IAM roles and security group IDs

### Customization Points
- Node instance types and sizes
- Scaling parameters (min/max/desired)
- Additional security groups
- Custom IAM policies
- Additional Helm charts

## 📞 Support & Troubleshooting

### Common Commands
```bash
# Check cluster status
kubectl get nodes
kubectl get pods -A

# View cluster info
aws eks describe-cluster --name my-cluster

# Check addon status
aws eks describe-addon --cluster-name my-cluster --addon-name vpc-cni
```

### Logs & Debugging
```bash
# EKS control plane logs
aws logs describe-log-groups --log-group-name-prefix "/aws/eks/my-cluster"

# Pod logs
kubectl logs -n kube-system deployment/cluster-autoscaler-aws-cluster-autoscaler

# Events
kubectl get events -n app-dev --sort-by='.lastTimestamp'
```

For detailed troubleshooting, see [TROUBLESHOOTING.md](./TROUBLESHOOTING.md)

## 📝 Terraform Outputs

After successful deployment, the following outputs are available:

| Output | Description | Usage |
|--------|-------------|-------|
| `kubectl_config_command` | Command to configure kubectl | Copy and execute |
| `k8s_namespace` | Application namespace name | Use in deployments |
| `k8s_service_account` | Service account name | Reference in pods |
| `efs_persistent_volume` | EFS PV name | For storage references |
| `efs_persistent_volume_claim` | EFS PVC path | Mount in containers |
| `cluster_autoscaler_role_arn` | Autoscaler IAM role | For troubleshooting |

## 🏷 Resource Tagging

All resources are tagged with:
- `environment`: dev
- `managed_by`: terraform  
- `project`: my-app
- `createdby`: admin@example.com
- `jira`: co-31043

## 📄 License & Compliance

This infrastructure follows your organization's security and compliance requirements:
- SOC 2 Type II compliance ready
- GDPR data protection measures
- Industry security best practices
- Regular security scanning and updates

---

**Last Updated**: September 2024  
**Maintained By**: DevOps Team  
**Version**: 1.0.0