resource "aws_security_group" "ems_web" {
  # Classroom exception CKV2_AWS_5: reserved for the future web tier.
  name        = "ems-web-security-group"
  description = "Restricted EMS web access"
  vpc_id      = aws_vpc.ims.id
  ingress     = []
  egress      = []
  tags        = { Name = "ems-web-sg" }
}

resource "aws_security_group" "ems_backend" {
  name        = "ems-backend-security-group"
  description = "Internal backend access"
  vpc_id      = aws_vpc.ims.id
  ingress     = []
  egress      = []
  tags        = { Name = "ems-backend-sg" }
}
