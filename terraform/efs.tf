# EFS — reference existing file system (preserved across cluster destroy/recreate)
# The EFS file system (fs-000af71af8e0370bc) is managed outside this module.
# Mount targets and security groups are recreated per cluster since they reference EKS SGs.

data "aws_efs_file_system" "efs" {
  file_system_id = var.efs_file_system_id
}

resource "aws_security_group" "efs" {
  name_prefix = "${var.efs_name}-efs-sg"
  description = "Security group for EFS mount targets"
  vpc_id      = local.vpc_id

  # Inbound NFS traffic from EKS
  ingress {
    description     = "NFS from EKS"
    from_port       = 2049
    to_port         = 2049
    protocol        = "tcp"
    security_groups = [module.eks.cluster_security_group_id, module.eks.node_security_group_id]
  }

  # Inbound NFS traffic from 10.0.0.0/8 range
  ingress {
    description = "NFS from 10.0.0.0/8 CIDR range"
    from_port   = 2049
    to_port     = 2049
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/8"]
  }

  # Outbound traffic
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(
    {
      Name = "${var.efs_name}-efs-sg"
    },
    local.default_tags
  )
}

resource "aws_efs_mount_target" "mount_targets" {
  depends_on      = [aws_security_group.efs]
  count           = length(local.private_subnet_ids)
  file_system_id  = data.aws_efs_file_system.efs.id
  subnet_id       = local.private_subnet_ids[count.index]
  security_groups = [aws_security_group.efs.id]
}
