resource "aws_instance" "ims" {
  ami                         = var.ami_id
  instance_type               = var.instance_type
  iam_instance_profile        = aws_iam_instance_profile.app.name
  subnet_id                   = aws_subnet.private.id
  vpc_security_group_ids      = [aws_security_group.ems_backend.id]
  associate_public_ip_address = false
  # Classroom exception CKV_AWS_126: retain standard EC2 monitoring.
  monitoring    = false
  ebs_optimized = true

  root_block_device {
    volume_type = "gp3"
    volume_size = 20
    encrypted   = true
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  tags = { Name = "${var.project_name}-server" }
}
