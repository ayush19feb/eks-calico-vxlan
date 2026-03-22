# EKS Cluster Troubleshooting Guide

## 🚨 Common Issues and Solutions

### Cluster Autoscaler Issues

#### Issue: CrashLoopBackOff during initial startup
**Symptoms:**
```
cluster-autoscaler-aws-cluster-autoscaler-xxx   0/1   CrashLoopBackOff   5 (49s ago)   4m6s
```

**Cause:** IAM permissions or ASG tags not properly configured

**Solution:**
```bash
# Check IAM role permissions
kubectl logs -n kube-system deployment/cluster-autoscaler-aws-cluster-autoscaler

# Verify ASG tags
aws autoscaling describe-auto-scaling-groups \
  --query 'AutoScalingGroups[?Tags[?Key==`k8s.io/cluster-autoscaler/my-cluster`]]'
```

**Fix:** Ensure node groups have proper tags:
- `k8s.io/cluster-autoscaler/enabled`
- `k8s.io/cluster-autoscaler/my-cluster`

### AWS Load Balancer Controller Issues

#### Issue: Controller not deploying ingress
**Check:**
```bash
kubectl logs -n kube-system deployment/aws-load-balancer-controller
kubectl get events -n kube-system --field-selector reason=FailedCreate
```

**Common fixes:**
1. Verify IAM role has `AWSLoadBalancerControllerIAMPolicy`
2. Check VPC ID in configuration
3. Ensure subnets are tagged for ALB discovery

### EFS CSI Driver Issues

#### Issue: PVC stuck in Pending
**Check:**
```bash
kubectl describe pvc -n app-dev
kubectl get events -n app-dev
```

**Solution:**
1. Verify EFS file system exists and is available
2. Check security group allows NFS traffic (port 2049)
3. Ensure EFS mount targets exist in cluster subnets

### Metrics Server Issues

#### Issue: Unable to get metrics
**Check:**
```bash
kubectl top nodes
kubectl top pods -n app-dev
```

**Fix:** Verify metrics server is running and API service is registered:
```bash
kubectl get apiservice v1beta1.metrics.k8s.io
```

### Node Issues

#### Issue: Nodes in NotReady state
**Check:**
```bash
kubectl get nodes
kubectl describe node <node-name>
```

**Common causes:**
1. VPC-CNI pod issues
2. Insufficient IAM permissions
3. Security group misconfiguration
4. Subnet capacity issues

### Networking Issues

#### Issue: Pods cannot communicate
**Diagnostics:**
```bash
# Check VPC-CNI status
kubectl get pods -n kube-system -l k8s-app=aws-node

# Test DNS resolution
kubectl run test-pod --image=busybox --rm -it -- nslookup kubernetes.default

# Check security groups
aws ec2 describe-security-groups --group-ids sg-xxxxx
```

## 🔧 Debugging Commands

### Cluster Information
```bash
# Cluster details
kubectl cluster-info
kubectl get nodes -o wide

# System pods status
kubectl get pods -n kube-system
kubectl get pods -n app-dev

# Events across all namespaces
kubectl get events -A --sort-by='.lastTimestamp'
```

### Component-specific Debugging
```bash
# EKS addons status
aws eks describe-addon --cluster-name my-cluster --addon-name vpc-cni
aws eks describe-addon --cluster-name my-cluster --addon-name coredns

# Load balancer controller logs
kubectl logs -n kube-system -l app.kubernetes.io/name=aws-load-balancer-controller

# Cluster autoscaler logs
kubectl logs -n kube-system -l app=cluster-autoscaler

# EFS CSI driver logs
kubectl logs -n kube-system -l app=efs-csi-controller
```

### Network Debugging
```bash
# Test pod networking
kubectl run network-test --image=nicolaka/netshoot --rm -it -- bash

# Check CNI configuration
kubectl get daemonset -n kube-system aws-node
```

### Storage Debugging
```bash
# EFS mount status
kubectl get pv,pvc -A
kubectl describe storageclass efs-sc

# Check EFS file system
aws efs describe-file-systems --file-system-id fs-000af71af8e0370bc
```

## 🔄 Recovery Procedures

### Restart Failed Pods
```bash
# Restart specific deployment
kubectl rollout restart deployment/cluster-autoscaler-aws-cluster-autoscaler -n kube-system

# Force pod recreation
kubectl delete pod -n kube-system -l app=cluster-autoscaler
```

### Reset Node Group
```bash
# Update node group to force refresh
aws eks update-nodegroup-config \
  --cluster-name my-cluster \
  --nodegroup-name generalworkload-v4 \
  --scaling-config minSize=1,maxSize=4,desiredSize=2
```

### Recreate Problem Resources
```bash
# Remove and recreate PVC
kubectl delete pvc efs-pvc -n app-dev
terraform apply -var-file=dev.tfvars -target=kubernetes_persistent_volume_claim.efs_pvc
```

## 🛠 Terraform Troubleshooting

### State Issues
```bash
# Refresh state
terraform refresh -var-file=dev.tfvars

# Import existing resources
terraform import kubernetes_namespace.app app-dev
```

### Apply Failures
```bash
# Target specific resources
terraform apply -var-file=dev.tfvars -target=module.eks

# Plan with detailed output
terraform plan -var-file=dev.tfvars -detailed-exitcode
```

### Resource Conflicts
```bash
# List terraform state
terraform state list

# Remove problematic resources from state
terraform state rm kubernetes_persistent_volume_claim.efs_pvc
```

## 🔍 Health Checks

### Quick System Check
```bash
#!/bin/bash
echo "=== EKS Cluster Health Check ==="

echo "1. Checking cluster status..."
kubectl get nodes

echo -e "\n2. Checking system pods..."
kubectl get pods -n kube-system | grep -v Running | grep -v Completed || echo "All system pods running"

echo -e "\n3. Checking storage..."
kubectl get pv,pvc -A

echo -e "\n4. Checking ingress controller..."
kubectl get pods -n kube-system -l app.kubernetes.io/name=aws-load-balancer-controller

echo -e "\n5. Checking metrics server..."
kubectl top nodes || echo "Metrics server not ready"

echo -e "\n6. Health check complete!"
```

### Performance Check
```bash
# Resource usage
kubectl top nodes
kubectl top pods -A

# Network performance
kubectl run speed-test --image=networkstatic/iperf3 --rm -it -- iperf3 -c iperf.scottlinux.com
```

## 📞 Escalation Procedures

### When to Escalate
1. Multiple nodes in NotReady state for >10 minutes
2. Control plane API unavailable
3. Critical system pods failing repeatedly
4. Data loss or corruption suspected

### Information to Gather
```bash
# Collect cluster information
kubectl cluster-info dump --output-directory=./cluster-dump

# AWS resource status
aws eks describe-cluster --name my-cluster
aws autoscaling describe-auto-scaling-groups

# Terraform state
terraform show -json > terraform-state.json
```

### Contact Information
- **Primary**: DevOps Team
- **Secondary**: AWS Support (if AWS resource issues)
- **Emergency**: On-call engineer

---

**Last Updated**: September 2024  
**Version**: 1.0.0