# ==============================================================================
# CloudWatch Logs 보존 기간 관리 (비용 최적화)
# ==============================================================================

import {
  to = aws_cloudwatch_log_group.backend
  id = "/ecs/healthassistant-backend-task"
}

resource "aws_cloudwatch_log_group" "backend" {
  name              = "/ecs/healthassistant-backend-task"
  retention_in_days = 30 # 30일 자동 만료 정책

  tags = {
    Name = "healthassistant-backend-log-group"
  }
}
