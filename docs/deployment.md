# EKS Cluster Deployment Guide

## 📋 Prerequisites

### Required Tools
- **AWS CLI** v2.x with configured credentials
- **Terraform** >= 1.5.0
- **kubectl** >= 1.28
- **Helm** >= 3.0

### Required Permissions
Your AWS credentials must have the following permissions:
- `AmazonEKSClusterPolicy`
- `AmazonEKSWorkerNodePolicy`
- `AmazonEKS_CNI_Policy`
- `AmazonEC2ContainerRegistryReadOnly`
- IAM permissions for creating roles and policies
- VPC and EC2 permissions for networking resources

### Validation Commands
```bash
# Check AWS access
aws sts get-caller-identity

# Verify tools
terraform --version
kubectl version --client
helm version
```

## 🚀 Step-by-Step Deployment

### Step 1: Clone and Navigate
```bash
cd /path/to/eks-calico-vxlan/terraform/dev-deployment/eks-cluster
```

### Step 2: Initialize Terraform
```bash
# Initialize Terraform backend
terraform init

# Validate configuration
terraform validate
```

### Step 3: Review Configuration
```bash
# Review the plan
terraform plan -var-file=dev.tfvars

# Check outputs will be generated
terraform plan -var-file=dev.tfvars | grep "Plan:"
```

### Step 4: Deploy Infrastructure
```bash
# Deploy with auto-approval (use with caution)
terraform apply -var-file=dev.tfvars -auto-approve

# OR deploy with manual confirmation
terraform apply -var-file=dev.tfvars
```

**Expected Deployment Time:** 15-20 minutes

### Step 5: Configure kubectl Access
```bash
# Configure kubectl
aws eks update-kubeconfig --region us-east-1 --name my-cluster

# Test access
kubectl get nodes
kubectl get pods -n kube-system
```

### Step 6: Verify Component Health
```bash
# Check all system pods are running
kubectl get pods -n kube-system

# Verify storage is ready
kubectl get pv,pvc -n app-dev

# Test metrics server
kubectl top nodes
```

## 🏗 Infrastructure Components

### What Gets Deployed

#### Core EKS Cluster
- **Cluster**: my-cluster (Kubernetes 1.33)
- **Node Group**: generalworkload-v4 (1-4 nodes)
- **Instance Type**: m5n.xlarge SPOT instances
- **AMI**: Amazon Linux 2023

#### EKS Addons
- CoreDNS (DNS resolution)
- VPC-CNI (Container networking)
- Kube-proxy (Network proxy)
- EFS CSI Driver (Storage)
- Pod Identity Agent (Authentication)

#### Additional Controllers
- AWS Load Balancer Controller (ALB/NLB)
- Cluster Autoscaler (Node scaling)
- Metrics Server (Resource metrics)

#### Storage & Networking
- EFS File System for persistent storage
- VPC with private subnets
- Security groups with minimal access
- IAM roles with proper permissions

### Resource Naming Convention
```
my-cluster                    # EKS cluster name
app-dev                       # Application namespace
generalworkload-v4                 # Node group name
fs-000af71af8e0370bc              # EFS file system ID
efs-sc                            # Storage class name
```

## 📊 Deployment Verification

### System Health Checks
```bash
#!/bin/bash
echo "=== Deployment Verification ==="

# 1. Cluster accessibility
echo "1. Testing cluster access..."
kubectl cluster-info

# 2. Node readiness
echo -e "\n2. Checking nodes..."
kubectl get nodes

# 3. System pods
echo -e "\n3. Checking system pods..."
kubectl get pods -n kube-system

# 4. Storage
echo -e "\n4. Checking storage..."
kubectl get pv,pvc -A

# 5. Ingress controller
echo -e "\n5. Checking ingress controller..."
kubectl get deployment -n kube-system aws-load-balancer-controller

# 6. Metrics
echo -e "\n6. Testing metrics..."
kubectl top nodes || echo "Metrics server starting..."

echo -e "\nVerification complete!"
```

### Expected Outputs
After successful deployment, you should see:

1. **Nodes**: 2 nodes in Ready state
2. **System Pods**: All pods Running (allow 2-3 minutes for startup)
3. **Storage**: PV and PVC in Bound state
4. **Metrics**: Node resource usage displayed

## 🔧 Configuration Options

### Environment Variables (dev.tfvars)

#### Cluster Configuration
```hcl
cluster_version = "1.33"                    # Latest Kubernetes version
cluster_endpoint_public_access = false      # Private cluster endpoint
```

#### Node Group Settings
```hcl
min_size = 1                               # Minimum nodes
max_size = 4                               # Maximum nodes  
desired_size = 2                           # Desired nodes
instance_types = ["m5n.xlarge"]            # Instance type
capacity_type = "SPOT"                     # Use SPOT instances
```

#### Networking
```hcl
vpc_id = "vpc-0placeholder000000"           # Target VPC
private_subnet_ids = [                     # Private subnets
  "subnet-0placeholder00001",
  "subnet-0placeholder00002"
]
```

### Customization Points

#### Scaling Configuration
```hcl
# Modify in dev.tfvars
eks_managed_node_groups = {
  generalworkload-v4 = {
    min_size = 2        # Change minimum
    max_size = 6        # Change maximum
    desired_size = 3    # Change desired
    instance_types = ["m5n.2xlarge"]  # Different instance type
  }
}
```

#### Additional Security Groups
```hcl
# Add to dev.tfvars
cluster_additional_security_group_ids = [
  "sg-0placeholder000000",
  "sg-xxxxxxxxx"  # Add additional SGs
]
```

## 🚨 Common Deployment Issues

### Issue 1: IAM Permissions
**Error**: `AccessDenied` during cluster creation
**Solution**: Verify AWS credentials have EKS permissions

### Issue 2: Subnet Capacity
**Error**: `InsufficientFreeAddresses`
**Solution**: Ensure subnets have sufficient IP addresses

### Issue 3: Resource Limits
**Error**: EC2 instance limit exceeded
**Solution**: Request limit increase or use different instance type

### Issue 4: KMS Key Conflicts
**Error**: `AlreadyExistsException` for KMS alias
**Solution**: Import existing resource or use different alias

## 🔄 Post-Deployment Steps

### Install Additional Components (Optional)
```bash
# Install AWS Load Balancer Controller (if not auto-deployed)
helm repo add eks https://aws.github.io/eks-charts
helm install aws-load-balancer-controller eks/aws-load-balancer-controller \
  -n kube-system \
  --set clusterName=my-cluster

# Install Prometheus (monitoring)
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm install prometheus prometheus-community/kube-prometheus-stack
```

### Configure Application Namespace
```bash
# Verify namespace exists
kubectl get namespace app-dev

# Create service account (if needed)
kubectl get serviceaccount eks-app-sa -n app-dev
```

### Test Storage
```bash
# Create test PVC
kubectl apply -f - <<EOF
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: test-pvc
  namespace: app-dev
spec:
  accessModes:
    - ReadWriteMany
  resources:
    requests:
      storage: 1Gi
  storageClassName: efs-sc
EOF

# Verify PVC is bound
kubectl get pvc test-pvc -n app-dev
```

## 📈 Scaling Operations

### Manual Node Scaling
```bash
# Scale node group
aws eks update-nodegroup-config \
  --cluster-name my-cluster \
  --nodegroup-name generalworkload-v4 \
  --scaling-config minSize=1,maxSize=6,desiredSize=3
```

### Cluster Version Updates
```bash
# Update cluster version (in dev.tfvars)
cluster_version = "1.34"  # When available

# Apply update
terraform plan -var-file=dev.tfvars
terraform apply -var-file=dev.tfvars
```

## 🧹 Cleanup Procedures

### Partial Cleanup
```bash
# Remove specific components
terraform destroy -var-file=dev.tfvars -target=helm_release.cluster_autoscaler
```

### Complete Cleanup
```bash
# WARNING: This will destroy ALL resources
terraform destroy -var-file=dev.tfvars

# Confirm by typing 'yes' when prompted
```

### Manual Resource Cleanup
Sometimes AWS resources need manual cleanup:
```bash
# Check for remaining load balancers
aws elbv2 describe-load-balancers --query 'LoadBalancers[?VpcId==`vpc-0placeholder000000`]'

# Check for remaining security groups
aws ec2 describe-security-groups --filters "Name=vpc-id,Values=vpc-0placeholder000000"
```

## 📝 Maintenance

### Regular Maintenance Tasks

#### Weekly
- Check node group health
- Review CloudWatch logs
- Verify backup procedures

#### Monthly  
- Update addon versions
- Security scanning
- Performance review

#### Quarterly
- Kubernetes version updates
- Capacity planning review
- Cost optimization analysis

### Monitoring Setup
```bash
# Enable container insights (optional)
aws logs create-log-group --log-group-name /aws/containerinsights/my-cluster/performance

# Install CloudWatch agent (optional)
kubectl apply -f https://raw.githubusercontent.com/aws-samples/amazon-cloudwatch-container-insights/latest/k8s-deployment-manifest-templates/deployment-mode/daemonset/container-insights-monitoring/cloudwatch-namespace.yaml
```

## 🏷 Tagging Strategy

All resources are tagged with:
```
environment = "dev"
managed_by = "terraform"
project = "my-app" 
createdby = "admin@example.com"
jira = "co-31043"
```

## 📞 Support

### Self-Service Resources
1. [README.md](./README.md) - Architecture overview
2. [TROUBLESHOOTING.md](./TROUBLESHOOTING.md) - Common issues
3. AWS EKS Documentation
4. Kubernetes Documentation

### Escalation
If deployment fails after following this guide:
1. Check [TROUBLESHOOTING.md](./TROUBLESHOOTING.md)
2. Review Terraform logs
3. Contact DevOps team with error details

---

**Last Updated**: September 2024  
**Version**: 1.0.0