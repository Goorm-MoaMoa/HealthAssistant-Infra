# ==============================================================================
# HealthAssistant ECS (Elastic Container Service) 클러스터 및 Fargate 서비스
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. ECS 클러스터 (healthassistant-cluster)
# ------------------------------------------------------------------------------
import {
  to = aws_ecs_cluster.main
  id = "healthassistant-cluster"
}

resource "aws_ecs_cluster" "main" {
  name = "healthassistant-cluster"

  configuration {
    execute_command_configuration {
      logging = "DEFAULT"
    }
  }
}

# ------------------------------------------------------------------------------
# 2. 최신 태스크 정의 조회 (Data Source)
#    CI/CD 배포로 리비전 번호(15, 16...)가 계속 올라가므로 data로 최신본 참조
# ------------------------------------------------------------------------------
data "aws_ecs_task_definition" "backend" {
  task_definition = "healthassistant-backend-task"
}

data "aws_ecs_task_definition" "worker" {
  task_definition = "healthassistant-analysis-worker-task"
}

# ------------------------------------------------------------------------------
# 3. 백엔드 ECS 서비스 (Spring Boot API 서버)
#    비용 절감을 위해 FARGATE_SPOT을 사용하며 ALB 타겟 그룹과 연결됨
# ------------------------------------------------------------------------------
import {
  to = aws_ecs_service.backend
  id = "healthassistant-cluster/healthassistant-backend-service"
}

resource "aws_ecs_service" "backend" {
  name                               = "healthassistant-backend-service"
  cluster                            = aws_ecs_cluster.main.id
  task_definition                    = data.aws_ecs_task_definition.backend.arn
  desired_count                      = 1
  health_check_grace_period_seconds  = 180
  availability_zone_rebalancing      = "ENABLED"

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
    subnets          = [aws_subnet.public_a.id, aws_subnet.public_c.id]
    security_groups  = [aws_security_group.backend.id]
    assign_public_ip = true
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.backend_ecs.arn
    container_name   = "backend"
    container_port   = 8080
  }

  # CI/CD 배포로 태스크 리비전이나 스케일링이 변경되어도 테라폼이 롤백하지 않도록 보호
  lifecycle {
    ignore_changes = [
      task_definition,
      desired_count
    ]
  }
}

# ------------------------------------------------------------------------------
# 4. AI 분석 워커 ECS 서비스 (FastAPI / PyTorch 비동기 워커)
#    SQS 대기열에서 메시지를 폴링하여 처리 (로드밸런서 없음)
# ------------------------------------------------------------------------------
import {
  to = aws_ecs_service.worker
  id = "healthassistant-cluster/healthassistant-analysis-worker-service"
}

resource "aws_ecs_service" "worker" {
  name                          = "healthassistant-analysis-worker-service"
  cluster                       = aws_ecs_cluster.main.id
  task_definition               = data.aws_ecs_task_definition.worker.arn
  desired_count                 = 1
  availability_zone_rebalancing = "ENABLED"
  enable_ecs_managed_tags       = true

  capacity_provider_strategy {
    capacity_provider = "FARGATE"
    weight            = 1
    base              = 0
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {
    subnets          = [aws_subnet.public_a.id, aws_subnet.public_c.id]
    security_groups  = [aws_security_group.worker.id]
    assign_public_ip = true
  }

  lifecycle {
    ignore_changes = [
      task_definition,
      desired_count
    ]
  }
}
