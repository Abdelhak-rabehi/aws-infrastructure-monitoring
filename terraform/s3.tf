# Création du bucket S3

resource "aws_s3_bucket" "ansible" {
  bucket_prefix = "ansible-ssm-"
  force_destroy = true

  tags = {
    Name = "${var.project_name}-ansible"
  }
}

# Blocage des accès publics

resource "aws_s3_bucket_public_access_block" "ansible" {
  bucket = aws_s3_bucket.ansible.id

  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}

# Suppression automatique des fichiers temporaires

resource "aws_s3_bucket_lifecycle_configuration" "ansible" {
  bucket = aws_s3_bucket.ansible.id

  rule {
    id     = "expire-ansible-transfers"
    status = "Enabled"

    filter {}

    expiration {
      days = 1
    }
  }
}