variable "aws_region" {
  description = "AWS region for the proposed infrastructure."
  type        = string
  default     = "ap-south-1"
}

variable "replica_aws_region" {
  description = "AWS region for the S3 replication destination. Must differ from aws_region."
  type        = string
  default     = "ap-southeast-1"
}

variable "project_name" {
  description = "Lowercase prefix for resource names."
  type        = string
  default     = "secure-ims"
}

variable "vpc_cidr" {
  description = "Address range for the VPC. Terraform derives two subnet CIDRs from it."
  type        = string
  default     = "10.20.0.0/16"
}

variable "ami_id" {
  description = "ID of an approved Linux AMI in the selected AWS region."
  type        = string
}

variable "instance_type" {
  description = "EC2 instance size."
  type        = string
  default     = "t3.micro"
}

variable "bucket_name" {
  description = "Globally unique name for the proposed private S3 bucket."
  type        = string
}

variable "s3_controls" {
  description = "Regional customer-managed S3 KMS key ARNs and existing same-account access-log buckets."
  type = object({
    primary_kms_key_arn       = string
    replica_kms_key_arn       = string
    primary_access_log_bucket = string
    replica_access_log_bucket = string
  })
}

variable "flow_log_kms_key_arn" {
  description = "Primary-region customer-managed KMS key ARN that authorizes CloudWatch Logs for the VPC flow log group."
  type        = string
}

variable "web_security_group_id" {
  description = "Existing web tier security group allowed to reach the API. Leave unset to deny inbound traffic."
  type        = string
  default     = null
}
