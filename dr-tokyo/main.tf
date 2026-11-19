# ==============================================================================
# HealthAssistant DR (Disaster Recovery) — Tokyo Region (ap-northeast-1)
# Backup & Restore 전략 기반 온디맨드 재해복구 스택 (평상시 리소스 0원 유지)
# 서울 리전(ap-northeast-2) 장기 장애 시 복제된 RDS 스냅샷 + ECR 이미지 + tfstate로 기동
# ==============================================================================

terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

variable "dr_region" {
  type        = string
  default     = "ap-northeast-1"
  description = "재해 복구 대상 리전 (도쿄)"
}

variable "rds_snapshot_id" {
  type        = string
  description = "도쿄 리전으로 복제된 최신 RDS 스냅샷 ID 또는 ARN"
}

variable "backend_image_tag" {
  type        = string
  default     = "latest"
  description = "도쿄 ECR로 복제된 백엔드 도커 이미지 태그"
}

variable "db_master_password" {
  type        = string
  sensitive   = true
  description = "복원 후 사용할 PostgreSQL 마스터 비밀번호 (SSM SecureString으로 안전하게 주입)"
}

variable "acm_certificate_arn" {
  type        = string
  default     = ""
  description = "도쿄 리전(ap-northeast-1) ACM SSL 인증서 ARN (미입력 시 HTTP 80 폴백, 입력 시 HTTPS 443 + HTTP->HTTPS 301 리다이렉트 및 405 메서드 차단 활성화)"
}

variable "analysis_outbox_enabled" {
  type        = bool
  default     = false
  description = "DR 환경에서 SQS 기반 AI 분석 Outbox 활성화 여부 (최소 복구 시 기본 비활성화)"
}

variable "cognito_sync_secret" {
  type        = string
  default     = ""
  sensitive   = true
  description = "Cognito 삭제 동기화용 내부 시크릿 (선택, 입력 시 SSM SecureString으로 주입)"
}

variable "firebase_credentials" {
  type        = string
  default     = ""
  sensitive   = true
  description = "Firebase 서비스 계정 JSON (선택, 입력 시 SSM SecureString으로 주입)"
}

variable "analysis_worker_secret" {
  type        = string
  default     = ""
  sensitive   = true
  description = "AI 분석 워커 인증 시크릿 (선택, 입력 시 SSM SecureString으로 주입)"
}

variable "analysis_server_url" {
  type        = string
  default     = ""
  description = "AI 분석 서버 엔드포인트 URL (선택)"
}

provider "aws" {
  region = var.dr_region
  default_tags {
    tags = {
      Project     = "HealthAssistant"
      Environment = "DR-Standby"
      ManagedBy   = "Terraform-DR"
    }
  }
}

data "aws_caller_identity" "current" {}

# ------------------------------------------------------------------------------
# 1. DR VPC & Multi-AZ 서브넷 (ap-northeast-1a / 1c)
# ------------------------------------------------------------------------------
resource "aws_vpc" "dr" {
  cidr_block           = "10.20.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags                 = { Name = "healthassistant-dr-vpc" }
}

resource "aws_internet_gateway" "dr" {
  vpc_id = aws_vpc.dr.id
  tags   = { Name = "healthassistant-dr-igw" }
}

resource "aws_subnet" "dr_public_a" {
  vpc_id                  = aws_vpc.dr.id
  cidr_block              = "10.20.1.0/24"
  availability_zone       = "${var.dr_region}a"
  map_public_ip_on_launch = true
  tags                    = { Name = "healthassistant-dr-public-a" }
}

resource "aws_subnet" "dr_public_c" {
  vpc_id                  = aws_vpc.dr.id
  cidr_block              = "10.20.2.0/24"
  availability_zone       = "${var.dr_region}c"
  map_public_ip_on_launch = true
  tags                    = { Name = "healthassistant-dr-public-c" }
}

resource "aws_subnet" "dr_private_a" {
  vpc_id            = aws_vpc.dr.id
  cidr_block        = "10.20.11.0/24"
  availability_zone = "${var.dr_region}a"
  tags              = { Name = "healthassistant-dr-private-a" }
}

resource "aws_subnet" "dr_private_c" {
  vpc_id            = aws_vpc.dr.id
  cidr_block        = "10.20.12.0/24"
  availability_zone = "${var.dr_region}c"
  tags              = { Name = "healthassistant-dr-private-c" }
}

resource "aws_route_table" "dr_public" {
  vpc_id = aws_vpc.dr.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.dr.id
  }
}

resource "aws_route_table_association" "dr_public_a" {
  subnet_id      = aws_subnet.dr_public_a.id
  route_table_id = aws_route_table.dr_public.id
}

resource "aws_route_table_association" "dr_public_c" {
  subnet_id      = aws_subnet.dr_public_c.id
  route_table_id = aws_route_table.dr_public.id
}

# ------------------------------------------------------------------------------
# 2. DR 보안 그룹 (ALB 80/443 -> Backend 8080 -> RDS 5432)
# ------------------------------------------------------------------------------
resource "aws_security_group" "dr_alb" {
  name   = "healthassistant-dr-alb-sg"
  vpc_id = aws_vpc.dr.id
  ingress {
    description = "HTTP (redirect to HTTPS or emergency fallback)"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  ingress {
    description = "HTTPS"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_security_group" "dr_backend" {
  name   = "healthassistant-dr-backend-sg"
  vpc_id = aws_vpc.dr.id
  ingress {
    from_port       = 8080
    to_port         = 8080
    protocol        = "tcp"
    security_groups = [aws_security_group.dr_alb.id]
  }
  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_security_group" "dr_rds" {
  name   = "healthassistant-dr-rds-sg"
  vpc_id = aws_vpc.dr.id
  ingress {
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.dr_backend.id]
  }
}

# ------------------------------------------------------------------------------
# 3. 도쿄 DR RDS PostgreSQL (복제된 스냅샷 기반 즉시 복원)
# ------------------------------------------------------------------------------
resource "aws_db_subnet_group" "dr_rds" {
  name       = "healthassistant-dr-rds-subnets"
  subnet_ids = [aws_subnet.dr_private_a.id, aws_subnet.dr_private_c.id]
}

resource "aws_db_instance" "dr_main" {
  identifier             = "goormdb-dr-tokyo"
  snapshot_identifier    = var.rds_snapshot_id
  instance_class         = "db.t3.micro"
  db_subnet_group_name   = aws_db_subnet_group.dr_rds.name
  vpc_security_group_ids = [aws_security_group.dr_rds.id]
  publicly_accessible    = false
  skip_final_snapshot    = true
  password               = var.db_master_password
}

# ------------------------------------------------------------------------------
# 4. 도쿄 DR ECS 클러스터 & Fargate 서비스 (서킷 브레이커 자동 롤백 포함)
# ------------------------------------------------------------------------------
resource "aws_ecs_cluster" "dr" {
  name = "healthassistant-dr-cluster"
}

resource "aws_lb" "dr" {
  name               = "alb-healthassistant-dr"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.dr_alb.id]
  subnets            = [aws_subnet.dr_public_a.id, aws_subnet.dr_public_c.id]
}

resource "aws_lb_target_group" "dr_backend" {
  name        = "tg-dr-backend-8080"
  port        = 8080
  protocol    = "HTTP"
  vpc_id      = aws_vpc.dr.id
  target_type = "ip"
  health_check {
    path                = "/actuator/health"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

resource "aws_lb_listener" "dr_http" {
  load_balancer_arn = aws_lb.dr.arn
  port              = 80
  protocol          = "HTTP"

  dynamic "default_action" {
    for_each = var.acm_certificate_arn != "" ? [1] : []
    content {
      type = "redirect"
      redirect {
        port        = "443"
        protocol    = "HTTPS"
        status_code = "HTTP_301"
      }
    }
  }

  dynamic "default_action" {
    for_each = var.acm_certificate_arn == "" ? [1] : []
    content {
      type             = "forward"
      target_group_arn = aws_lb_target_group.dr_backend.arn
    }
  }
}

resource "aws_lb_listener" "dr_https" {
  count             = var.acm_certificate_arn != "" ? 1 : 0
  load_balancer_arn = aws_lb.dr.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.acm_certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.dr_backend.arn
  }
}

# 서울 운영(alb.tf)과 동일하게 비허용 HTTP 메서드(PROPFIND/TRACE/TRACK/CONNECT/MKCOL) 405 차단
resource "aws_lb_listener_rule" "dr_block_unallowed_methods" {
  listener_arn = var.acm_certificate_arn != "" ? aws_lb_listener.dr_https[0].arn : aws_lb_listener.dr_http.arn
  priority     = 10

  action {
    type = "fixed-response"
    fixed_response {
      content_type = "text/plain"
      message_body = "Method Not Allowed"
      status_code  = "405"
    }
  }

  condition {
    http_request_method {
      values = ["PROPFIND", "TRACE", "TRACK", "CONNECT", "MKCOL"]
    }
  }
}

# ------------------------------------------------------------------------------
# 5. 도쿄 DR CloudWatch 로그 그룹 & SSM Parameter Store 시크릿
# ------------------------------------------------------------------------------
resource "aws_cloudwatch_log_group" "dr_backend" {
  name              = "/ecs/healthassistant-dr-backend-task"
  retention_in_days = 14
}

locals {
  dr_optional_secret_keys = toset(compact([
    nonsensitive(var.cognito_sync_secret != "") ? "COGNITO_SYNC_SECRET" : "",
    nonsensitive(var.firebase_credentials != "") ? "FIREBASE_CREDENTIALS" : "",
    nonsensitive(var.analysis_worker_secret != "") ? "ANALYSIS_WORKER_SECRET" : "",
    var.analysis_server_url != "" ? "ANALYSIS_SERVER_URL" : ""
  ]))

  dr_optional_secret_values = {
    COGNITO_SYNC_SECRET    = var.cognito_sync_secret
    FIREBASE_CREDENTIALS   = var.firebase_credentials
    ANALYSIS_WORKER_SECRET = var.analysis_worker_secret
    ANALYSIS_SERVER_URL    = var.analysis_server_url
  }
}

resource "aws_ssm_parameter" "dr_db_password" {
  name  = "/healthassistant/dr/DB_PASSWORD"
  type  = "SecureString"
  value = var.db_master_password
}

resource "aws_ssm_parameter" "dr_optional_secrets" {
  for_each = local.dr_optional_secret_keys
  name     = "/healthassistant/dr/${each.key}"
  type     = "SecureString"
  value    = local.dr_optional_secret_values[each.key]
}

resource "aws_iam_role" "dr_ecs_exec" {
  name = "healthassistant-dr-ecs-exec-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ecs-tasks.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "dr_ecs_exec" {
  role       = aws_iam_role.dr_ecs_exec.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy"
}

resource "aws_iam_role_policy" "dr_ecs_exec_ssm" {
  name = "healthassistant-dr-ecs-exec-ssm-policy"
  role = aws_iam_role.dr_ecs_exec.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["ssm:GetParameters", "kms:Decrypt"]
      Resource = "arn:aws:ssm:${var.dr_region}:${data.aws_caller_identity.current.account_id}:parameter/healthassistant/dr/*"
    }]
  })
}

resource "aws_ecs_task_definition" "dr_backend" {
  family                   = "healthassistant-dr-backend-task"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = "512"
  memory                   = "1024"
  execution_role_arn       = aws_iam_role.dr_ecs_exec.arn

  container_definitions = jsonencode([{
    name      = "backend"
    image     = "${data.aws_caller_identity.current.account_id}.dkr.ecr.${var.dr_region}.amazonaws.com/healthassistant-backend:${var.backend_image_tag}"
    essential = true
    portMappings = [{
      containerPort = 8080
      protocol      = "tcp"
    }]
    # 서울 운영 Task Definition(:28)과 동일한 보안·환경 설정 정합성 유지
    environment = [
      { name = "SPRING_PROFILES_ACTIVE", value = "prod" },
      { name = "SPRINGDOC_API_DOCS_ENABLED", value = "false" },
      { name = "SPRINGDOC_SWAGGER_UI_ENABLED", value = "false" },
      { name = "ANALYSIS_OUTBOX_ENABLED", value = tostring(var.analysis_outbox_enabled) },
      { name = "ANALYSIS_OUTBOX_REGION", value = var.dr_region },
      { name = "DB_URL", value = "jdbc:postgresql://${aws_db_instance.dr_main.endpoint}/healthassistant" }
    ]
    secrets = concat(
      [{ name = "DB_PASSWORD", valueFrom = aws_ssm_parameter.dr_db_password.arn }],
      [for k, param in aws_ssm_parameter.dr_optional_secrets : { name = k, valueFrom = param.arn }]
    )
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        "awslogs-group"         = aws_cloudwatch_log_group.dr_backend.name
        "awslogs-region"        = var.dr_region
        "awslogs-stream-prefix" = "ecs"
      }
    }
  }])
}

resource "aws_ecs_service" "dr_backend" {
  name                              = "healthassistant-dr-backend-service"
  cluster                           = aws_ecs_cluster.dr.id
  task_definition                   = aws_ecs_task_definition.dr_backend.arn
  desired_count                     = 1
  health_check_grace_period_seconds = 180
  availability_zone_rebalancing     = "ENABLED"

  capacity_provider_strategy {
    capacity_provider = "FARGATE_SPOT"
    weight            = 1
    base              = 0
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {
    subnets          = [aws_subnet.dr_public_a.id, aws_subnet.dr_public_c.id]
    security_groups  = [aws_security_group.dr_backend.id]
    assign_public_ip = true
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.dr_backend.arn
    container_name   = "backend"
    container_port   = 8080
  }

  depends_on = [aws_lb_listener.dr_http]
}

output "dr_alb_dns_name" {
  value = aws_lb.dr.dns_name
}

output "dr_rds_endpoint" {
  value = aws_db_instance.dr_main.endpoint
}
