resource "aws_s3_bucket" "reports" {
  bucket = var.bucket_name
  tags   = { Name = "${var.project_name}-reports" }
}

resource "aws_s3_bucket" "reports_replica" {
  provider = aws.replica
  bucket   = "${var.bucket_name}-replica"
  tags     = { Name = "${var.project_name}-reports-replica" }
}

resource "aws_s3_bucket_versioning" "reports" {
  bucket = aws_s3_bucket.reports.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_versioning" "reports_replica" {
  provider = aws.replica
  bucket   = aws_s3_bucket.reports_replica.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_replication_configuration" "reports" {
  depends_on = [
    aws_s3_bucket_versioning.reports,
    aws_s3_bucket_versioning.reports_replica,
    aws_s3_bucket_server_side_encryption_configuration.reports,
    aws_s3_bucket_server_side_encryption_configuration.reports_replica,
    aws_iam_role_policy.reports_replication
  ]

  role   = aws_iam_role.reports_replication.arn
  bucket = aws_s3_bucket.reports.id

  rule {
    id     = "replicate-reports"
    status = "Enabled"

    filter {}

    delete_marker_replication {
      status = "Disabled"
    }

    source_selection_criteria {
      sse_kms_encrypted_objects {
        status = "Enabled"
      }
    }

    destination {
      bucket        = aws_s3_bucket.reports_replica.arn
      storage_class = "STANDARD"

      encryption_configuration {
        replica_kms_key_id = var.s3_controls.replica_kms_key_arn
      }
    }
  }

  lifecycle {
    precondition {
      condition     = var.aws_region != var.replica_aws_region
      error_message = "The S3 replication destination must be in a different AWS region."
    }
  }
}

resource "aws_s3_bucket_public_access_block" "reports" {
  bucket                  = aws_s3_bucket.reports.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_public_access_block" "reports_replica" {
  provider                = aws.replica
  bucket                  = aws_s3_bucket.reports_replica.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "reports" {
  bucket = aws_s3_bucket.reports.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = var.s3_controls.primary_kms_key_arn
    }
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "reports_replica" {
  provider = aws.replica
  bucket   = aws_s3_bucket.reports_replica.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = var.s3_controls.replica_kms_key_arn
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "reports" {
  bucket = aws_s3_bucket.reports.id

  rule {
    id     = "abort-incomplete-uploads"
    status = "Enabled"
    filter {}

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "reports_replica" {
  provider = aws.replica
  bucket   = aws_s3_bucket.reports_replica.id

  rule {
    id     = "abort-incomplete-uploads"
    status = "Enabled"
    filter {}

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

resource "aws_s3_bucket_logging" "reports" {
  bucket        = aws_s3_bucket.reports.id
  target_bucket = var.s3_controls.primary_access_log_bucket
  target_prefix = "${var.project_name}/reports/"

  lifecycle {
    precondition {
      condition     = var.s3_controls.primary_access_log_bucket != aws_s3_bucket.reports.bucket
      error_message = "Use a separate primary access-log bucket to avoid recursive logging."
    }
  }
}

resource "aws_s3_bucket_logging" "reports_replica" {
  provider      = aws.replica
  bucket        = aws_s3_bucket.reports_replica.id
  target_bucket = var.s3_controls.replica_access_log_bucket
  target_prefix = "${var.project_name}/reports-replica/"

  lifecycle {
    precondition {
      condition     = var.s3_controls.replica_access_log_bucket != aws_s3_bucket.reports_replica.bucket
      error_message = "Use a separate replica access-log bucket to avoid recursive logging."
    }
  }
}

resource "aws_s3_bucket_notification" "reports" {
  bucket      = aws_s3_bucket.reports.id
  eventbridge = true
}

resource "aws_s3_bucket_notification" "reports_replica" {
  provider    = aws.replica
  bucket      = aws_s3_bucket.reports_replica.id
  eventbridge = true
}
