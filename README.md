# EKS with Calico VXLAN Overlay

Production-ready Terraform module for deploying Amazon EKS with **Calico CNI in VXLAN mode** — replacing the default AWS VPC CNI to avoid consuming VPC subnet IPs for pod networking.

## The Problem

AWS VPC CNI assigns a real VPC IP to every pod. In environments with limited subnet CIDR space, you quickly run out of IPs:

```
VPC Subnet: 10.0.1.0/24 → 254 usable IPs
20 nodes × 17 pods each = 340 IPs needed → NOT ENOUGH
```

## The Solution

Calico VXLAN overlay gives pods IPs from a **separate, private range** (`192.168.0.0/16`) that doesn't consume VPC subnet IPs:

```
VPC Subnet IPs:   Used only for nodes (20 IPs)
Pod IPs:          192.168.0.0/16 (65,536 IPs via Calico overlay)
Max pods/node:    110 (vs ~17 with VPC CNI on m5.large)
```

## What This Does

1. **Creates an EKS cluster** using the `terraform-aws-modules/eks/aws` module (v20.37+)
2. **Installs Calico** via Tigera Operator Helm chart (v3.29.2)
3. **Configures VXLAN overlay** with `192.168.0.0/16` pod CIDR, BGP disabled
4. **Removes AWS VPC CNI** — deletes the `aws-node` DaemonSet and cleans up stale CNI config from all nodes
5. **Sets `maxPods: 110`** via AL2023 nodeadm config (vs the VPC CNI default of ~17-58)
6. **Includes** ALB Ingress Controller, EFS CSI driver, EKS Pod Identity Agent

## Architecture

```
┌─────────────────────────────────────────────────────┐
│  EKS Cluster                                         │
│                                                       │
│  ┌─────────────┐  ┌─────────────┐  ┌─────────────┐ │
│  │   Node 1     │  │   Node 2     │  │   Node 3     │ │
│  │  VPC IP:     │  │  VPC IP:     │  │  VPC IP:     │ │
│  │  10.0.1.10   │  │  10.0.1.11   │  │  10.0.1.12   │ │
│  │              │  │              │  │              │ │
│  │  Pods:       │  │  Pods:       │  │  Pods:       │ │
│  │  192.168.0.x │  │  192.168.1.x │  │  192.168.2.x │ │
│  │  (up to 110) │  │  (up to 110) │  │  (up to 110) │ │
│  └──────┬───────┘  └──────┬───────┘  └──────┬───────┘ │
│         └─────── VXLAN tunnel ────────┘               │
│                  (encapsulated)                        │
└─────────────────────────────────────────────────────┘
```

## Quick Start

### Prerequisites

- Terraform >= 1.0
- AWS CLI configured
- `kubectl` installed
- An existing VPC with private subnets

### 1. Configure

```bash
cd terraform
cp example.tfvars my-cluster.tfvars
```

Edit `my-cluster.tfvars`:

```hcl
env             = "dev"
cluster_name    = "my-cluster"
cluster_version = "1.31"
region          = "us-east-1"

vpc_id             = "vpc-0xxxxxxxxxxxxxxxxx"
vpc_cidr           = "10.0.0.0/16"
private_subnet_ids = ["subnet-0xxxxx", "subnet-0yyyyy"]

cluster_additional_security_group_ids = ["sg-0xxxxxxxx"]
cluster_endpoint_public_access        = false

eks_managed_node_groups = {
  workers = {
    min_size     = 2
    max_size     = 5
    desired_size = 2
  }
}
```

### 2. Deploy

```bash
cd terraform
terraform init
terraform plan -var-file=my-cluster.tfvars
terraform apply -var-file=my-cluster.tfvars
```

### 3. Verify Calico

```bash
aws eks update-kubeconfig --region us-east-1 --name my-cluster

# Check Calico pods are running
kubectl get pods -n calico-system

# Check aws-node is gone
kubectl get ds -n kube-system  # should NOT show aws-node

# Verify pod IPs are from 192.168.0.0/16
kubectl get pods -A -o wide | grep 192.168
```

## Project Structure

```
eks-calico-vxlan/
  terraform/
    eks.tf                    EKS cluster (nodes, addons, access entries)
    calico.tf                 Calico: Tigera Operator + VXLAN config + VPC CNI cleanup
    iam.tf                    IAM roles (Pod Identity, EFS, ALB controller)
    security-groups.tf        Node and cluster security groups
    alb-ingress-controller.tf AWS Load Balancer Controller via Helm
    efs.tf                    EFS filesystem + mount targets
    k8s-manifests.tf          Kubernetes resources (namespaces, service accounts)
    additional-components.tf  Extra cluster components
    locals.tf                 Local variables
    variables.tf              Input variables
    outputs.tf                Cluster outputs (endpoint, name, OIDC)
    versions.tf               Provider version constraints
    provider.tf               AWS + Kubernetes + Helm providers
    example.tfvars            Example variable values
  docs/
    deployment.md             Step-by-step deployment guide
    troubleshooting.md        Common issues and fixes
  scripts/
    validate-security-groups.sh   Verify SG rules after deployment
  README.md
```

## Key Design Decisions

### Why Calico VXLAN over AWS VPC CNI?

| Feature | AWS VPC CNI | Calico VXLAN |
|---------|------------|--------------|
| Pod IPs from | VPC subnets (limited) | Overlay network (unlimited) |
| Max pods/node (m5.large) | ~29 (3 ENIs × 10 IPs - 1) | **110** |
| Subnet IP usage | 1 IP per pod | 1 IP per node only |
| Network policy | Needs Calico addon anyway | Built-in |
| Cross-node traffic | Direct VPC routing | VXLAN encapsulated |
| Latency overhead | None | ~5-10% (encapsulation) |

### Why disable BGP?

In VPC environments, BGP peering between nodes is unnecessary and can conflict with VPC routing. VXLAN provides a simpler overlay that works in any VPC topology without route table changes.

### Why AL2023 with nodeadm?

Amazon Linux 2023 replaces the legacy `bootstrap.sh` with `nodeadm` for node configuration. The `maxPods: 110` setting is applied via `cloudinit_pre_nodeadm` in the node group config.

### Why delete aws-node DaemonSet AND clean up conflist?

Simply deleting the `aws-node` DaemonSet is not enough. The VPC CNI writes `/etc/cni/net.d/10-aws.conflist` to each node, and this file persists after the DaemonSet is removed. Since `"aws"` sorts before `"calico"` lexicographically, kubelet picks the stale AWS config and pods fail with `connection refused` on the dead aws-cni gRPC socket. A cleanup DaemonSet removes the conflist from all nodes.

## Troubleshooting

**Pods stuck in ContainerCreating:**
```bash
# Check if aws-node conflist still exists on nodes
kubectl debug node/<node-name> -it --image=busybox -- ls /host/etc/cni/net.d/
# If 10-aws.conflist exists, re-run the cleanup DaemonSet from calico.tf
```

**Pods can't reach external services:**
```bash
# Verify NAT outgoing is enabled in Calico
kubectl get installation default -o yaml | grep natOutgoing
# Should show: natOutgoing: Enabled
```

**Node NotReady after Calico install:**
```bash
# Check Calico node pods
kubectl get pods -n calico-system
# Check for VXLAN interface
kubectl debug node/<node-name> -it --image=busybox -- ip link show vxlan.calico
```

See [docs/troubleshooting.md](docs/troubleshooting.md) for more.

## Requirements

| Name | Version |
|------|---------|
| Terraform | >= 1.0 |
| AWS Provider | >= 5.0 |
| EKS Module | ~> 20.37 |
| Calico (Tigera Operator) | v3.29.2 |
| Kubernetes | 1.29 - 1.31 |

## License

MIT License — free to use, modify, and distribute.
