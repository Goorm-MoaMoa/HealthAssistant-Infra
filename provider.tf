# ==============================================================================
# 1. 테라폼 및 프로바이더 요구사항 정의
# ==============================================================================
terraform {
  # 사용할 테라폼 최소 버전
  required_version = ">= 1.5.0"

  # S3 원격 백엔드 설정 (장부 클라우드 보관 및 DynamoDB 동시 작업 락)
  backend "s3" {
    bucket         = "healthassistant-tfstate-522448739569"
    key            = "healthassistant/terraform.tfstate"
    region         = "ap-northeast-2"
    dynamodb_table = "healthassistant-tfstate-lock"
    encrypt        = true
  }

  # 사용할 프로바이더 플러그인 정의
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0" # 최신 AWS Provider 5.x 대역 사용
    }
  }
}

# ==============================================================================
# 2. AWS 프로바이더 접속 설정
# ==============================================================================
provider "aws" {
  region = "ap-northeast-2" # HealthAssistant 서비스가 운영 중인 서울 리전

  # 테라폼으로 생성/관리되는 모든 리소스에 자동으로 부착될 기본 태그
  default_tags {
    tags = {
      Project   = "HealthAssistant"
      ManagedBy = "Terraform"
    }
  }
}

# ------------------------------------------------------------------------------
# 3. 버지니아 북부(us-east-1) 프로바이더 (CloudFront 전용 SSL/TLS 인증서 모니터링)
# ------------------------------------------------------------------------------
provider "aws" {
  alias  = "us_east_1"
  region = "us-east-1"

  default_tags {
    tags = {
      Project   = "HealthAssistant"
      ManagedBy = "Terraform"
    }
  }
}

