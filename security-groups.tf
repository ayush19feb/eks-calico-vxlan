# ALB Security Group
resource "aws_security_group" "alb" {
  name        = var.alb_sg_name
  description = "Security group for ALB ingress controller"
  vpc_id      = local.vpc_id

  # Allow inbound traffic from 10.0.0.0/8 on ports 80 and 443
  ingress {
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/8"]
    description = "Allow HTTP traffic from internal network"
  }

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/8"]
    description = "Allow HTTPS traffic from internal network"
  }

  # Allow all outbound traffic
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
    description = "Allow all outbound traffic"
  }

  tags = merge(
    local.default_tags,
    {
      Name = var.alb_sg_name
    }
  )
}