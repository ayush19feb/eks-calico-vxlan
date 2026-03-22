# VPN Routing Issue — EKS Private Endpoint Unreachable

**Date**: 2026-02-28
**Reporter**: Ayush Gupta (AWS Cloud Architect)
**Priority**: High — Blocking EKS cluster deployment completion

---

## Problem

The newly deployed EKS cluster (`my-cluster`) in the DEV AWS account has a **private-only API endpoint**. Terraform and kubectl commands from local Mac cannot reach the Kubernetes API because the VPN does not route traffic to the EKS VPC CIDR.

## Environment Details

| Item | Value |
|---|---|
| AWS Account | 123456789012 (DEV) |
| Region | us-east-1 |
| EKS Cluster Name | my-cluster |
| Kubernetes Version | 1.35 |
| VPC CIDR | 10.215.64.0/22 |
| EKS API Endpoint | `13D79CD204103435C77E4EE9F13B851B.sk1.us-east-1.eks.amazonaws.com` |
| Endpoint Private IPs | 10.215.66.35, 10.215.67.7 |
| Endpoint Port | 443 (HTTPS) |
| Public Access | Disabled (`cluster_endpoint_public_access = false`) |

## Symptoms

- DNS resolves the EKS endpoint correctly to private IPs (`10.215.66.35`, `10.215.67.7`)
- VPN tunnel interfaces are UP (`utun0`, `utun1`, `utun2`, `utun3`)
- **No route exists** in the local routing table for `10.215.x.x` — traffic never enters the VPN tunnel
- All connections to `10.215.66.35:443` and `10.215.67.7:443` time out

### Error Message (Terraform)
```
Error: Kubernetes cluster unreachable: Get
"https://13D79CD204103435C77E4EE9F13B851B.sk1.us-east-1.eks.amazonaws.com/version":
dial tcp 10.215.67.7:443: i/o timeout
```

### Diagnostic Commands Run
```bash
# DNS resolves correctly
$ nslookup 13D79CD204103435C77E4EE9F13B851B.sk1.us-east-1.eks.amazonaws.com
Name:   ...eks.amazonaws.com
Address: 10.215.66.35
Address: 10.215.67.7

# No routes to 10.215.x.x via VPN
$ netstat -rn | grep "10.215"
(no output)

# Connection times out
$ curl -sk --connect-timeout 10 https://13D79CD204103435C77E4EE9F13B851B.sk1.us-east-1.eks.amazonaws.com/version
curl: (28) Connection timed out

# Ping unreachable
$ ping -c 2 -W 3 10.215.67.7
(timeout)
```

## Request to IT/Network Team

Please add the following CIDR to the VPN split-tunnel routing configuration:

| CIDR | Purpose |
|---|---|
| **10.215.64.0/22** | DEV AWS VPC — contains EKS cluster private API endpoint and worker nodes |

This route is needed so that engineers can:
1. Run `terraform apply` to deploy Kubernetes resources to the EKS cluster
2. Use `kubectl` to manage workloads on the cluster
3. Access the EKS API endpoint from local dev machines over VPN

### Subnets Within This CIDR

| Subnet | IPs (approximate) | Usage |
|---|---|---|
| Private Subnet AZ-a | 10.215.64.x – 10.215.65.x | EKS worker nodes, EFS mount targets |
| Private Subnet AZ-b | 10.215.66.x – 10.215.67.x | EKS worker nodes, EFS mount targets, EKS API ENIs |

## Impact

- **12 Kubernetes resources** cannot be deployed (Calico CNI, namespaces, storage, Helm charts for ALB controller, autoscaler)
- The EKS cluster AWS infrastructure is fully provisioned but **non-functional** without these K8s-layer resources
- No workloads can be deployed until VPN routing is fixed or public endpoint access is temporarily enabled

## Workaround (If VPN Fix Is Delayed)

Temporarily enable EKS public endpoint access:
- Set `cluster_endpoint_public_access = true` in Terraform
- Apply remaining resources
- Disable public access afterward

This is less secure but unblocks deployment immediately.
