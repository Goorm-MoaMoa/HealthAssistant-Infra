# ==============================================================================
# Route 53 CNAME 및 호스팅 영역 삭제 방지 IAM 정책
# ==============================================================================

# 1. Route 53 삭제 차단 고객 관리형 IAM 정책
resource "aws_iam_policy" "route53_protection" {
  name        = "HealthAssistant-Route53-Protection-Policy"
  description = "Denies deletion of Route 53 Hosted Zone and CNAME records for HealthAssistant"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "DenyRoute53DeleteAndChanges"
        Effect = "Deny"
        Action = [
          "route53:DeleteHostedZone",
          "route53:ChangeResourceRecordSets"
        ]
        Resource = "arn:aws:route53:::hostedzone/Z09409391JBVHIE8LTELQ"
      }
    ]
  })

  tags = {
    Environment = "prod"
    Purpose     = "CNAMEDeletionProtection"
  }
}

# 2. 관리자 계정(goorm-youngseok)에 정책 연결
resource "aws_iam_user_policy_attachment" "attach_to_admin" {
  user       = "goorm-youngseok"
  policy_arn = aws_iam_policy.route53_protection.arn
}
