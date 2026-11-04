# ==============================================================================
# Route 53 DNS 관리 및 ACM SSL/TLS 인증서 자동 갱신 검증 CNAME 보호
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. HealthAssistant 메인 도메인 호스팅 영역 (Route 53 Hosted Zone)
# ------------------------------------------------------------------------------
import {
  to = aws_route53_zone.main
  id = "Z09409391JBVHIE8LTELQ"
}

resource "aws_route53_zone" "main" {
  name    = "healthassistant.cloud"
  comment = ""

  tags = {
    Environment = "prod"
    ManagedBy   = "Terraform"
  }

  lifecycle {
    prevent_destroy = true
  }
}

# ------------------------------------------------------------------------------
# 2. 백엔드 ALB SSL/TLS 인증서 DNS 자동 검증용 CNAME 레코드 (ap-northeast-2)
# ------------------------------------------------------------------------------
import {
  to = aws_route53_record.acm_backend_validation
  id = "Z09409391JBVHIE8LTELQ__8ca4a3a1c8a81ac17c4058c4efe3a23c.healthassistant.cloud._CNAME"
}

resource "aws_route53_record" "acm_backend_validation" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "_8ca4a3a1c8a81ac17c4058c4efe3a23c.healthassistant.cloud"
  type    = "CNAME"
  ttl     = 300
  records = ["_c7d7d08b0a6a5ba9d035c034204874c5.jkddzztszm.acm-validations.aws."]

  # ACM 자동 갱신을 위한 필수 레코드로, 실수 삭제를 원천 차단
  lifecycle {
    prevent_destroy = true
  }
}

# ------------------------------------------------------------------------------
# 3. 프론트엔드 CloudFront SSL/TLS 인증서 DNS 자동 검증용 CNAME 레코드 (us-east-1)
# ------------------------------------------------------------------------------
import {
  to = aws_route53_record.acm_frontend_validation
  id = "Z09409391JBVHIE8LTELQ__90b0c42bdeec9b4dc292e332912a2aac.www.healthassistant.cloud._CNAME"
}

resource "aws_route53_record" "acm_frontend_validation" {
  zone_id = aws_route53_zone.main.zone_id
  name    = "_90b0c42bdeec9b4dc292e332912a2aac.www.healthassistant.cloud"
  type    = "CNAME"
  ttl     = 300
  records = ["_446faf4dd43c0c6f3d81a337c33b58ba.jkddzztszm.acm-validations.aws."]

  # ACM 자동 갱신을 위한 필수 레코드로, 실수 삭제를 원천 차단
  lifecycle {
    prevent_destroy = true
  }
}
