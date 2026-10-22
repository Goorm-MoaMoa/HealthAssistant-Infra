# ==============================================================================
# HealthAssistant ECR (Amazon Elastic Container Registry)
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. 백엔드 도커 이미지 저장소 (Spring Boot API 서버)
# ------------------------------------------------------------------------------
import {
  to = aws_ecr_repository.backend
  id = "healthassistant-backend"
}

resource "aws_ecr_repository" "backend" {
  name                 = "healthassistant-backend"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = false
  }

  encryption_configuration {
    encryption_type = "AES256"
  }
}

# ------------------------------------------------------------------------------
# 2. AI 분석 워커 도커 이미지 저장소 (FastAPI / PyTorch 분석 워커)
# ------------------------------------------------------------------------------
import {
  to = aws_ecr_repository.analysis
  id = "healthassistant-analysis"
}

resource "aws_ecr_repository" "analysis" {
  name                 = "healthassistant-analysis"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = false
  }

  encryption_configuration {
    encryption_type = "AES256"
  }
}
