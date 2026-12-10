resource "aws_security_group" "app" {
  name        = "${var.project_name}-app"
  description = "Allow the application port from the public subnet and HTTPS within the VPC."
  vpc_id      = aws_vpc.ims.id

  ingress {
    description = "Application traffic from a future edge service in the public subnet."
    from_port   = 8080
    to_port     = 8080
    protocol    = "tcp"
    cidr_blocks = [aws_subnet.public.cidr_block]
  }

  egress {
    description = "HTTPS to future private endpoints."
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [aws_vpc.ims.cidr_block]
  }

  tags = { Name = "${var.project_name}-app" }
}
