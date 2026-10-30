# ==============================================================================
# HealthAssistant 주요 인프라 출력값 (Outputs)
# terraform apply 후 터미널에 한눈에 확인할 수 있는 엔드포인트 목록
# ==============================================================================

output "alb_dns_name" {
  description = "Application Load Balancer DNS 도메인 주소"
  value       = aws_lb.main.dns_name
}

output "api_endpoint" {
  description = "HealthAssistant 백엔드 API 서비스 도메인"
  value       = "https://api.healthassistant.cloud"
}

output "monitoring_server_public_ip" {
  description = "모니터링 EC2 서버 공인 IP"
  value       = aws_instance.monitoring.public_ip
}

output "grafana_url" {
  description = "그라파나 대시보드 웹 접속 주소"
  value       = "http://${aws_instance.monitoring.public_ip}:3000"
}

output "prometheus_url" {
  description = "프로메테우스 웹 접속 주소"
  value       = "http://${aws_instance.monitoring.public_ip}:9090"
}

output "rds_endpoint" {
  description = "RDS PostgreSQL 데이터베이스 엔드포인트"
  value       = aws_db_instance.main.endpoint
}

output "sqs_analysis_queue_url" {
  description = "비동기 AI 분석 요청 SQS 큐 URL"
  value       = aws_sqs_queue.analysis_requests.url
}

output "ecr_backend_repository_url" {
  description = "Spring Boot 백엔드 ECR 도커 레지스트리 URL"
  value       = aws_ecr_repository.backend.repository_url
}

output "ecr_analysis_repository_url" {
  description = "AI 분석 워커 ECR 도커 레지스트리 URL"
  value       = aws_ecr_repository.analysis.repository_url
}

output "s3_tfstate_bucket" {
  description = "테라폼 상태 장부(tfstate) 보관 S3 버킷"
  value       = aws_s3_bucket.terraform_state.bucket
}

output "ecs_backend_autoscaling_cpu_policy_arn" {
  description = "백엔드 ECS CPU 60% 목표 추적 오토 스케일링 정책 ARN"
  value       = aws_appautoscaling_policy.backend_cpu.arn
}

output "ecs_backend_autoscaling_memory_policy_arn" {
  description = "백엔드 ECS Memory 80% 목표 추적 오토 스케일링 정책 ARN"
  value       = aws_appautoscaling_policy.backend_memory.arn
}

output "aws_budget_arn" {
  description = "AWS 비용 감시 및 초과 경보 예산 ARN"
  value       = aws_budgets_budget.zero_spend.arn
}
