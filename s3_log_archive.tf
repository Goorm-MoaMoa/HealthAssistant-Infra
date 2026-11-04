# ==============================================================================
# 장기 컴플라이언스(1~2년) 및 비용 절감을 위한 S3 Glacier 로그 아카이빙
# + Kinesis Data Firehose 실시간 로그 스트리밍 파이프라인
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. 로그 아카이빙 전용 S3 버킷 생성
# ------------------------------------------------------------------------------
resource "aws_s3_bucket" "log_archive" {
  bucket = "healthassistant-logs-archive-522448739569"

  tags = {
    Name        = "healthassistant-logs-archive"
    Environment = "prod"
    Purpose     = "ComplianceLogArchive"
  }
}

# ------------------------------------------------------------------------------
# 2. 버킷 보안 설정 (퍼블릭 접근 완전 차단 & 기본 암호화)
# ------------------------------------------------------------------------------
resource "aws_s3_bucket_public_access_block" "log_archive_public_block" {
  bucket = aws_s3_bucket.log_archive.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "log_archive_crypto" {
  bucket = aws_s3_bucket.log_archive.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# ------------------------------------------------------------------------------
# 3. S3 수명 주기 규칙 (Glacier 자동 전환 및 2년 보존 정책)
# ------------------------------------------------------------------------------
resource "aws_s3_bucket_lifecycle_configuration" "log_lifecycle" {
  bucket = aws_s3_bucket.log_archive.id

  rule {
    id     = "archive-to-glacier-and-deep-archive"
    status = "Enabled"

    filter {} # 버킷 내 모든 로그 파일 대상

    # [규칙 1] 30일 경과 시 저비용 Glacier Flexible로 자동 전환 (비용 85% 절감)
    transition {
      days          = 30
      storage_class = "GLACIER"
    }

    # [규칙 2] 1년(365일) 경과 시 극저비용 Deep Archive로 전환 (비용 97% 절감)
    transition {
      days          = 365
      storage_class = "DEEP_ARCHIVE"
    }

    # [규칙 3] 2년(730일) 경과 시 법적 의무 종료로 자동 영구 삭제
    expiration {
      days = 730
    }
  }
}

# ------------------------------------------------------------------------------
# 4. CloudWatch Logs 수동 내보내기용 버킷 정책
# ------------------------------------------------------------------------------
resource "aws_s3_bucket_policy" "allow_cloudwatch_export" {
  bucket = aws_s3_bucket.log_archive.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AllowALBAccessLogsPut"
        Effect = "Allow"
        Principal = {
          AWS = "arn:aws:iam::600734575887:root"
        }
        Action   = "s3:PutObject"
        Resource = "${aws_s3_bucket.log_archive.arn}/alb-access-logs/*"
      },
      {
        Sid    = "AllowCloudWatchLogsExport"
        Effect = "Allow"
        Principal = {
          Service = "logs.ap-northeast-2.amazonaws.com"
        }
        Action   = "s3:PutObject"
        Resource = "${aws_s3_bucket.log_archive.arn}/*"
      },
      {
        Sid    = "AllowCloudWatchLogsAclCheck"
        Effect = "Allow"
        Principal = {
          Service = "logs.ap-northeast-2.amazonaws.com"
        }
        Action   = "s3:GetBucketAcl"
        Resource = aws_s3_bucket.log_archive.arn
      },
      {
        Sid       = "AllowSSLRequestsOnly"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource = [
          aws_s3_bucket.log_archive.arn,
          "${aws_s3_bucket.log_archive.arn}/*"
        ]
        Condition = {
          Bool = {
            "aws:SecureTransport" = "false"
          }
        }
      }
    ]
  })
}

# ------------------------------------------------------------------------------
# 5. Kinesis Firehose 전송용 IAM 역할 (S3 쓰기 권한)
# ------------------------------------------------------------------------------
resource "aws_iam_role" "firehose_role" {
  name = "healthassistant-firehose-s3-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "firehose.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy" "firehose_s3_policy" {
  name = "healthassistant-firehose-s3-policy"
  role = aws_iam_role.firehose_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:AbortMultipartUpload",
          "s3:GetBucketLocation",
          "s3:GetObject",
          "s3:ListBucket",
          "s3:ListBucketMultipartUploads",
          "s3:PutObject"
        ]
        Resource = [
          aws_s3_bucket.log_archive.arn,
          "${aws_s3_bucket.log_archive.arn}/*"
        ]
      }
    ]
  })
}

# ------------------------------------------------------------------------------
# 6. Kinesis Data Firehose 전송 스트림 (GZIP 자동 압축 & 날짜별 파티셔닝)
# ------------------------------------------------------------------------------
resource "aws_kinesis_firehose_delivery_stream" "log_stream" {
  name        = "healthassistant-backend-log-stream"
  destination = "extended_s3"

  extended_s3_configuration {
    role_arn   = aws_iam_role.firehose_role.arn
    bucket_arn = aws_s3_bucket.log_archive.arn

    # 5MB 쌓이거나 300초(5분) 지나면 S3로 묶어서 발송
    buffering_size     = 5
    buffering_interval = 300
    compression_format = "GZIP"

    # 날짜별 폴더 자동 파티셔닝 (연/월/일)
    prefix              = "ecs-backend-logs/year=!{timestamp:yyyy}/month=!{timestamp:MM}/day=!{timestamp:dd}/"
    error_output_prefix = "ecs-backend-logs-error/!{firehose:error-output-type}/year=!{timestamp:yyyy}/"
  }
}

# ------------------------------------------------------------------------------
# 7. CloudWatch Logs용 IAM 역할 (Firehose로 로그 쏠 수 있는 권한)
# ------------------------------------------------------------------------------
resource "aws_iam_role" "cloudwatch_to_firehose_role" {
  name = "healthassistant-cw-to-firehose-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "logs.ap-northeast-2.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy" "cloudwatch_firehose_policy" {
  name = "healthassistant-cw-firehose-policy"
  role = aws_iam_role.cloudwatch_to_firehose_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["firehose:PutRecord", "firehose:PutRecordBatch"]
        Resource = aws_kinesis_firehose_delivery_stream.log_stream.arn
      }
    ]
  })
}

# ------------------------------------------------------------------------------
# 8. CloudWatch 구독 필터 (백엔드 로그를 Firehose로 실시간 전달)
# ------------------------------------------------------------------------------
resource "aws_cloudwatch_log_subscription_filter" "backend_log_filter" {
  name            = "healthassistant-backend-to-firehose"
  log_group_name  = "/ecs/healthassistant-backend-task"
  filter_pattern  = "" # 모든 로그 실시간 스트리밍
  destination_arn = aws_kinesis_firehose_delivery_stream.log_stream.arn
  role_arn        = aws_iam_role.cloudwatch_to_firehose_role.arn
}
