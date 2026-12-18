resource "aws_security_group" "ems_backend" {
  name        = "ems-backend-security-group"
  description = "Internal backend access"
  vpc_id      = aws_vpc.ims.id
  egress      = []
  tags        = { Name = "ems-backend-sg" }
}
