# The web tier is managed separately. Keep the API closed until its group is supplied.
resource "aws_security_group_rule" "backend_from_web" {
  count                    = var.web_security_group_id == null ? 0 : 1
  type                     = "ingress"
  from_port                = 5000
  to_port                  = 5000
  protocol                 = "tcp"
  security_group_id        = aws_security_group.ems_backend.id
  source_security_group_id = var.web_security_group_id
  description              = "API access from the existing web tier"
}
