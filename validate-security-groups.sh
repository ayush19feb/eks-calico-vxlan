#!/bin/bash

# Script to validate EKS security group configuration
# This script checks if the security groups are properly configured for ALB ingress

set -e

echo "🔍 Validating EKS Security Group Configuration"
echo "=============================================="

# Get current directory
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

# Check if terraform is initialized
if [ ! -d ".terraform" ]; then
    echo "❌ Terraform not initialized. Run 'terraform init' first."
    exit 1
fi

echo "📋 Planning Terraform changes..."
terraform plan -var-file=dev.tfvars -out=security-groups.tfplan

echo ""
echo "🔍 Checking current security group rules..."

# Get the node security group ID from current state
NODE_SG_ID=$(terraform output -raw node_security_group_id 2>/dev/null || echo "")
CLUSTER_SG_ID=$(terraform output -raw cluster_security_group_id 2>/dev/null || echo "")
ALB_SG_ID=$(terraform output -raw alb_security_group_id 2>/dev/null || echo "")

if [ -n "$NODE_SG_ID" ]; then
    echo "📊 Current Node Security Group: $NODE_SG_ID"
    
    # Check if port 8080 is allowed
    echo "🔍 Checking port 8080 access..."
    aws ec2 describe-security-groups --group-ids "$NODE_SG_ID" \
        --query 'SecurityGroups[0].IpPermissions[?FromPort<=`8080` && ToPort>=`8080`].[FromPort,ToPort,IpProtocol,UserIdGroupPairs[0].GroupId]' \
        --output table
else
    echo "⚠️  Could not get node security group ID from current state"
fi

if [ -n "$CLUSTER_SG_ID" ]; then
    echo "📊 Current Cluster Security Group: $CLUSTER_SG_ID"
else
    echo "⚠️  Could not get cluster security group ID from current state"
fi

if [ -n "$ALB_SG_ID" ]; then
    echo "📊 Current ALB Security Group: $ALB_SG_ID"
else
    echo "⚠️  Could not get ALB security group ID from current state"
fi

echo ""
echo "🎯 Proposed Changes Summary:"
echo "1. ✅ Added security group rules for cluster SG → nodes (ports 8000-8080)"
echo "2. ✅ Enhanced ALB ingress controller to use custom security group"
echo "3. ✅ Added conditional rule for primary cluster security group"
echo ""
echo "📋 To apply changes:"
echo "   terraform apply security-groups.tfplan"
echo ""
echo "🔍 After applying, verify with:"
echo "   kubectl get pods -n app-dev"
echo "   aws elbv2 describe-target-health --target-group-arn <TARGET-GROUP-ARN>"