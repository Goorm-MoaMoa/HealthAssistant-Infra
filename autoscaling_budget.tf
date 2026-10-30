# ==============================================================================
# HealthAssistant 오토 스케일링 (Application Auto Scaling) 및 비용 예산 관리 (AWS Budgets)
#
# 구성 요소:
# 1. 백엔드 ECS 서비스 오토 스케일링 타겟 (aws_appautoscaling_target.backend)
# 2. CPU 목표 추적 스케일링 정책 - 60% 기준 (aws_appautoscaling_policy.backend_cpu)
# 3. Memory 목표 추적 스케일링 정책 - 80% 기준 (aws_appautoscaling_policy.backend_memory)
# 4. AWS 비용 예산 및 초과 경보 자동화 (aws_budgets_budget.zero_spend)
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. 백엔드 ECS 서비스 오토 스케일링 타겟 정의
# 역할: 트래픽 변화에 따라 백엔드 컨테이너 개수를 최소 1개 ~ 최대 4개 범위에서 제어합니다.
#       (평상시 최소 1대 유지로 비용 절감, 부하 시 최대 4대까지 상시 자동 확장/축소)
# ------------------------------------------------------------------------------
import {
  to = aws_appautoscaling_target.backend
  id = "ecs/service/healthassistant-cluster/healthassistant-backend-service/ecs:service:DesiredCount"
}

resource "aws_appautoscaling_target" "backend" {
  service_namespace  = "ecs"
  resource_id        = "service/${aws_ecs_cluster.main.name}/${aws_ecs_service.backend.name}"
  scalable_dimension = "ecs:service:DesiredCount"
  min_capacity       = 1
  max_capacity       = 4

  # 오토 스케일링 일시정지 모두 해제 (false = 상시 자동 확장/축소 활성화)
  suspended_state {
    dynamic_scaling_in_suspended  = false
    dynamic_scaling_out_suspended = false
    scheduled_scaling_suspended   = false
  }
}

# ------------------------------------------------------------------------------
# 2. CPU 기반 Target Tracking 오토 스케일링 정책 (목표치: 평균 CPU 60%)
# 역할: 백엔드 컨테이너 평균 CPU가 60%를 넘으면 60초 쿨다운으로 즉시 확장(Scale-Out)하고,
#       부하가 해소되면 300초(5분) 대기 후 안전하게 축소(Scale-In)합니다.
# ------------------------------------------------------------------------------
import {
  to = aws_appautoscaling_policy.backend_cpu
  id = "ecs/service/healthassistant-cluster/healthassistant-backend-service/ecs:service:DesiredCount/ecs-cpu-target-tracking-60"
}

resource "aws_appautoscaling_policy" "backend_cpu" {
  name               = "ecs-cpu-target-tracking-60"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.backend.resource_id
  scalable_dimension = aws_appautoscaling_target.backend.scalable_dimension
  service_namespace  = aws_appautoscaling_target.backend.service_namespace

  target_tracking_scaling_policy_configuration {
    target_value       = 60.0
    scale_out_cooldown = 60
    scale_in_cooldown  = 300

    predefined_metric_specification {
      predefined_metric_type = "ECSServiceAverageCPUUtilization"
    }
  }
}

# ------------------------------------------------------------------------------
# 3. Memory 기반 Target Tracking 오토 스케일링 정책 (목표치: 평균 메모리 80%)
# 역할: JVM 힙/컨테이너 메모리 점유율이 80%를 초과할 경우 OOM(Out Of Memory) 방지를 위해
#       컨테이너를 자동 증설합니다.
# ------------------------------------------------------------------------------
import {
  to = aws_appautoscaling_policy.backend_memory
  id = "ecs/service/healthassistant-cluster/healthassistant-backend-service/ecs:service:DesiredCount/ecs-memory-target-tracking-70"
}

resource "aws_appautoscaling_policy" "backend_memory" {
  name               = "ecs-memory-target-tracking-70"
  policy_type        = "TargetTrackingScaling"
  resource_id        = aws_appautoscaling_target.backend.resource_id
  scalable_dimension = aws_appautoscaling_target.backend.scalable_dimension
  service_namespace  = aws_appautoscaling_target.backend.service_namespace

  target_tracking_scaling_policy_configuration {
    target_value       = 80.0
    scale_out_cooldown = 60
    scale_in_cooldown  = 300
    disable_scale_in   = false

    predefined_metric_specification {
      predefined_metric_type = "ECSServiceAverageMemoryUtilization"
    }
  }
}

# ------------------------------------------------------------------------------
# 4. AWS Budgets 기반 클라우드 비용 감시 및 자동 알림
# 역할: 월 예산 $50 한도를 설정하고, 80% 및 100% 초과 시 담당자 이메일로 경보 발송
# ------------------------------------------------------------------------------
import {
  to = aws_budgets_budget.zero_spend
  id = "522448739569:My Zero-Spend Budget"
}

resource "aws_budgets_budget" "zero_spend" {
  name              = "My Zero-Spend Budget"
  budget_type       = "COST"
  limit_amount      = "50.0" # 현실적인 월 운영 예산 한도 ($50 USD)
  limit_unit        = "USD"
  time_unit         = "MONTHLY"
  time_period_start = "2025-06-01_00:00"

  # 1. 예산의 80%($40) 도달 시 조기 주의 경보
  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 80
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [
      "alert@example.com",
      "alert@example.com"
    ]
  }

  # 2. 예산의 100%($50) 초과 시 긴급 경보
  notification {
    comparison_operator        = "GREATER_THAN"
    threshold                  = 100
    threshold_type             = "PERCENTAGE"
    notification_type          = "ACTUAL"
    subscriber_email_addresses = [
      "alert@example.com",
      "alert@example.com"
    ]
  }
}
