# ==============================================================================
# HealthAssistant ALB (Application Load Balancer) 및 대상 그룹(Target Group)
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. 로드 밸런서 (alb-healthassistant)
#    인터넷 트래픽(HTTP 80, HTTPS 443)을 받아 ECS 백엔드로 분산
# ------------------------------------------------------------------------------
resource "aws_lb" "main" {
  name               = "alb-healthassistant"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets = [
    aws_subnet.public_a.id,
    aws_subnet.public_b.id,
    aws_subnet.public_c.id
  ]

  enable_deletion_protection = false

  # ALB 액세스 로그 S3 저장 (X-Amzn-Trace-Id 및 HTTP 인입 트래픽 추적)
  access_logs {
    bucket  = aws_s3_bucket.log_archive.id
    prefix  = "alb-access-logs"
    enabled = true
  }

  # S3 버킷 정책이 완전히 생성된 후 ALB 로그 활성화를 수행하도록 의존성 보장 (Race Condition 방지)
  depends_on = [aws_s3_bucket_policy.allow_cloudwatch_export]

  lifecycle {
    prevent_destroy = true
  }
}

# ------------------------------------------------------------------------------
# 2. ECS 백엔드 대상 그룹 (tg-backend-ecs-8080)
#    Fargate 파드가 동적 IP를 할당받으므로 target_type은 "ip" 사용
# ------------------------------------------------------------------------------
import {
  to = aws_lb_target_group.backend_ecs
  id = "arn:aws:elasticloadbalancing:ap-northeast-2:522448739569:targetgroup/tg-backend-ecs-8080/4508d229a02411d1"
}

resource "aws_lb_target_group" "backend_ecs" {
  name        = "tg-backend-ecs-8080"
  port        = 8080
  protocol    = "HTTP"
  vpc_id      = aws_vpc.main.id
  target_type = "ip"

  # 심층 헬스체크(Deep Health Check): Spring Boot Actuator 연동으로 DB 및 핵심 컴포넌트 실시간 검증
  health_check {
    enabled             = true
    protocol            = "HTTP"
    port                = "traffic-port"
    path                = "/actuator/health"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
    matcher             = "200"
  }
}

# ------------------------------------------------------------------------------
# 3. HTTP 리스너 (Port 80)
#    모든 HTTP 평문 요청을 HTTPS(Port 443)로 영구 리다이렉트 (HTTP_301)
# ------------------------------------------------------------------------------
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.main.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"

    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

# ------------------------------------------------------------------------------
# 4. HTTPS 리스너 (Port 443)
#    ACM SSL/TLS 인증서로 암호화 통신 후 ECS 백엔드 대상 그룹으로 포워딩
# ------------------------------------------------------------------------------
resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.main.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09"
  certificate_arn   = "arn:aws:acm:ap-northeast-2:522448739569:certificate/faef4d95-dc0b-4e72-98f3-bc0ec3d352c1"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.backend_ecs.arn
  }
}
# ------------------------------------------------------------------------------
# 5. 불필요한 HTTP Method 차단 규칙 (W-08 보안 조치)
#    WebDAV 및 악용 가능한 메소드(TRACE, TRACK, PROPFIND 등) 요청 시 ALB 단에서 405 차단
# ------------------------------------------------------------------------------
resource "aws_lb_listener_rule" "block_unallowed_methods" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 10

  action {
    type = "fixed-response"
    fixed_response {
      content_type = "text/plain"
      message_body = "405 Method Not Allowed"
      status_code  = "405"
    }
  }

  condition {
    http_request_method {
      values = ["TRACE", "TRACK", "CONNECT", "PROPFIND", "MKCOL"]
    }
  }
}

# ------------------------------------------------------------------------------
# 6. Actuator 메트릭(/actuator/prometheus 등) 외부 접근 차단 규칙
#    모니터링 EC2 고정 EIP에서만 스크래핑을 허용하고 외부 요청은 403 차단
#    (/actuator/health 는 헬스체크 용도로 계속 허용)
# ------------------------------------------------------------------------------
resource "aws_lb_listener_rule" "allow_actuator_from_monitoring" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 20

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.backend_ecs.arn
  }

  condition {
    path_pattern {
      values = ["/actuator", "/actuator/info", "/actuator/prometheus", "/actuator/prometheus/*"]
    }
  }

  condition {
    source_ip {
      values = ["${aws_eip.monitoring.public_ip}/32"]
    }
  }
}

resource "aws_lb_listener_rule" "block_actuator_external" {
  listener_arn = aws_lb_listener.https.arn
  priority     = 21

  action {
    type = "fixed-response"
    fixed_response {
      content_type = "application/json"
      message_body = "{\"error\":\"Forbidden\"}"
      status_code  = "403"
    }
  }

  condition {
    path_pattern {
      values = ["/actuator", "/actuator/info", "/actuator/prometheus", "/actuator/prometheus/*"]
    }
  }
}
