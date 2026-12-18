resource "aws_vpc" "ims" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "${var.project_name}-vpc" }
}

resource "aws_default_security_group" "ims" {
  vpc_id  = aws_vpc.ims.id
  ingress = []
  egress  = []
}

resource "aws_cloudwatch_log_group" "vpc_flow" {
  name = "/aws/vpc/flow-logs/${var.project_name}"
  # Classroom exception CKV_AWS_338: capture traffic with 90-day retention.
  retention_in_days = 90
  kms_key_id        = var.flow_log_kms_key_arn
}

resource "aws_flow_log" "ims" {
  vpc_id               = aws_vpc.ims.id
  traffic_type         = "ALL"
  log_destination_type = "cloud-watch-logs"
  log_destination      = aws_cloudwatch_log_group.vpc_flow.arn
  iam_role_arn         = aws_iam_role.vpc_flow.arn

  depends_on = [aws_iam_role_policy.vpc_flow]
}

resource "aws_subnet" "public" {
  vpc_id                  = aws_vpc.ims.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, 1)
  map_public_ip_on_launch = false
  tags                    = { Name = "${var.project_name}-public" }
}

resource "aws_subnet" "private" {
  vpc_id                  = aws_vpc.ims.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, 2)
  map_public_ip_on_launch = false
  tags                    = { Name = "${var.project_name}-private" }
}

resource "aws_internet_gateway" "ims" {
  vpc_id = aws_vpc.ims.id
  tags   = { Name = "${var.project_name}-igw" }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.ims.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.ims.id
  }
  tags = { Name = "${var.project_name}-public" }
}

resource "aws_route_table" "private" {
  vpc_id = aws_vpc.ims.id
  tags   = { Name = "${var.project_name}-private" }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "private" {
  subnet_id      = aws_subnet.private.id
  route_table_id = aws_route_table.private.id
}
