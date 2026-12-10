variable "aws_region" {
  description = "AWS region for the proposed infrastructure."
  type        = string
  default     = "ap-south-1"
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
