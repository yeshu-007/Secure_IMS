resource "aws_security_group_rule" "web_https_ingress" {
  type              = "ingress"
  from_port         = 443
  to_port           = 443
  protocol          = "tcp"
  security_group_id = aws_security_group.ems_web.id
  cidr_blocks       = ["0.0.0.0/0"]
  description       = "Public HTTPS access"
}

resource "aws_security_group_rule" "backend_from_web" {
  type                     = "ingress"
  from_port                = 5000
  to_port                  = 5000
  protocol                 = "tcp"
  security_group_id        = aws_security_group.ems_backend.id
  source_security_group_id = aws_security_group.ems_web.id
  description              = "API access from web tier"
}

resource "aws_security_group_rule" "web_to_backend" {
  type                     = "egress"
  from_port                = 5000
  to_port                  = 5000
  protocol                 = "tcp"
  security_group_id        = aws_security_group.ems_web.id
  source_security_group_id = aws_security_group.ems_backend.id
  description              = "Web tier to backend"
}

resource "aws_security_group_rule" "web_https" {
  type              = "egress"
  from_port         = 443
  to_port           = 443
  protocol          = "tcp"
  security_group_id = aws_security_group.ems_web.id
  cidr_blocks       = ["0.0.0.0/0"]
  description       = "Outbound HTTPS"
}
