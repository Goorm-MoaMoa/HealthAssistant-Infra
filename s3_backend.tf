# ==============================================================================
# HealthAssistant Terraform Remote State (S3 & DynamoDB)
# 팀 협업 및 장부 영구 보관용 인프라
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. 테라폼 상태 파일(tfstate) 전용 S3 버킷
# ------------------------------------------------------------------------------
resource "aws_s3_bucket" "terraform_state" {
  bucket = "healthassistant-tfstate-522448739569"

  lifecycle {
    prevent_destroy = true
  }
}

# ------------------------------------------------------------------------------
# 2. S3 버전 관리 활성화 (과거 시점 장부 복원 가능)
# ------------------------------------------------------------------------------
resource "aws_s3_bucket_versioning" "terraform_state_versioning" {
  bucket = aws_s3_bucket.terraform_state.id

  versioning_configuration {
    status = "Enabled"
  }
}

# ------------------------------------------------------------------------------
# 3. S3 기본 암호화 설정 (SSE-S3 AES256)
# ------------------------------------------------------------------------------
resource "aws_s3_bucket_server_side_encryption_configuration" "terraform_state_crypto" {
  bucket = aws_s3_bucket.terraform_state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# ------------------------------------------------------------------------------
# 4. S3 퍼블릭 액세스 완전 차단 (보안 필수)
# ------------------------------------------------------------------------------
resource "aws_s3_bucket_public_access_block" "terraform_state_public_block" {
  bucket = aws_s3_bucket.terraform_state.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ------------------------------------------------------------------------------
# 5. 동시 작업 충돌 방지용 DynamoDB Lock 테이블
# ------------------------------------------------------------------------------
resource "aws_dynamodb_table" "terraform_lock" {
  name         = "healthassistant-tfstate-lock"
  billing_mode = "PAY_PER_REQUEST" # 온디맨드 (사용한 만큼만 과금, 평상시 0원)
  hash_key     = "LockID"

  attribute {
    name = "LockID"
    type = "S"
  }

  lifecycle {
    prevent_destroy = true
  }
}
