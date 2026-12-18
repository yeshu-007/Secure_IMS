output "vpc_id" {
  value = aws_vpc.ims.id
}

output "public_subnet_id" {
  value = aws_subnet.public.id
}

output "private_subnet_id" {
  value = aws_subnet.private.id
}

output "instance_id" {
  value = aws_instance.ims.id
}

output "security_group_id" {
  value = aws_security_group.ems_backend.id
}

output "storage_bucket" {
  value = aws_s3_bucket.reports.bucket
}

output "application_role_arn" {
  value = aws_iam_role.app.arn
}
