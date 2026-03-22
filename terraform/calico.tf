# Calico CNI — replaces AWS VPC CNI with VXLAN overlay networking
# Pods get IPs from 192.168.0.0/16 (Calico-managed) instead of consuming VPC subnet IPs

# Install Tigera Operator for Calico
resource "helm_release" "tigera_operator" {
  depends_on = [module.eks]

  name             = "tigera-operator"
  repository       = "https://docs.tigera.io/calico/charts"
  chart            = "tigera-operator"
  namespace        = "tigera-operator"
  create_namespace = true
  version          = "v3.29.2"

  wait    = true
  timeout = 300
}

# Calico Installation custom resource
resource "kubectl_manifest" "calico_installation" {
  depends_on = [helm_release.tigera_operator]

  yaml_body = <<-YAML
apiVersion: operator.tigera.io/v1
kind: Installation
metadata:
  name: default
spec:
  kubernetesProvider: EKS
  cni:
    type: Calico
  calicoNetwork:
    bgp: Disabled
    ipPools:
    - name: default-ipv4-ippool
      cidr: 192.168.0.0/16
      encapsulation: VXLAN
      natOutgoing: Enabled
      nodeSelector: all()
    linuxDataplane: Iptables
  YAML
}

# Calico APIServer — enables calicoctl, kubectl access to Calico resources,
# and NetworkPolicy visibility in the Kubernetes API
resource "kubectl_manifest" "calico_apiserver" {
  depends_on = [kubectl_manifest.calico_installation]

  yaml_body = <<-YAML
apiVersion: operator.tigera.io/v1
kind: APIServer
metadata:
  name: default
spec: {}
  YAML
}

# Delete aws-node DaemonSet and remove stale aws-cni conflist after Calico is installed
# The VPC CNI DaemonSet writes /etc/cni/net.d/10-aws.conflist on each node.
# Even after the DaemonSet is deleted, that conflist persists and takes precedence
# over Calico's 10-calico.conflist (lexicographic: "aws" < "calico"), causing pods
# to fail with "connection refused" on the dead aws-cni gRPC socket (127.0.0.1:50051).
resource "null_resource" "delete_aws_node" {
  depends_on = [kubectl_manifest.calico_apiserver]

  triggers = {
    cluster_endpoint = module.eks.cluster_endpoint
    cluster_name     = module.eks.cluster_name
  }

  provisioner "local-exec" {
    command = <<-EOT
      aws eks update-kubeconfig --region ${local.region} --name ${module.eks.cluster_name}

      # Step 1: Delete the VPC CNI DaemonSet
      kubectl delete daemonset aws-node -n kube-system --ignore-not-found=true
      echo "AWS VPC CNI aws-node DaemonSet deleted"

      # Step 2: Remove stale 10-aws.conflist from all nodes via a cleanup DaemonSet
      kubectl apply -f - <<'CLEANUP'
      apiVersion: apps/v1
      kind: DaemonSet
      metadata:
        name: cleanup-aws-cni-conflist
        namespace: kube-system
      spec:
        selector:
          matchLabels:
            app: cleanup-aws-cni-conflist
        template:
          metadata:
            labels:
              app: cleanup-aws-cni-conflist
          spec:
            hostNetwork: true
            tolerations:
            - operator: Exists
            initContainers:
            - name: cleanup
              image: public.ecr.aws/docker/library/busybox:stable
              command: ["sh", "-c", "rm -f /host/etc/cni/net.d/10-aws.conflist && echo 'Removed 10-aws.conflist'"]
              volumeMounts:
              - name: cni-cfg
                mountPath: /host/etc/cni/net.d
            containers:
            - name: pause
              image: public.ecr.aws/docker/library/busybox:stable
              command: ["sh", "-c", "sleep 30"]
            volumes:
            - name: cni-cfg
              hostPath:
                path: /etc/cni/net.d
      CLEANUP

      echo "Waiting for cleanup DaemonSet to complete on all nodes..."
      sleep 20
      kubectl delete daemonset cleanup-aws-cni-conflist -n kube-system --ignore-not-found=true
      echo "AWS VPC CNI cleanup complete — Calico is now the sole CNI"
    EOT
  }
}
