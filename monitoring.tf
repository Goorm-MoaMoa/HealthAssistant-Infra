# ==============================================================================
# HealthAssistant Monitoring EC2 & IAM Role
# 프로메테우스(9090), 그라파나(3000), 노드 익스포터(9100) 구동 서버
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. 모니터링 EC2 전용 IAM 역할 및 CloudWatch 읽기 권한 연결
# ------------------------------------------------------------------------------
import {
  to = aws_iam_role.monitoring
  id = "healthassistant-monitoring-role"
}

resource "aws_iam_role" "monitoring" {
  name        = "healthassistant-monitoring-role"
  description = "healthassistant-monitoring-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })
}

import {
  to = aws_iam_role_policy_attachment.monitoring_cloudwatch
  id = "healthassistant-monitoring-role/arn:aws:iam::aws:policy/CloudWatchReadOnlyAccess"
}

resource "aws_iam_role_policy_attachment" "monitoring_cloudwatch" {
  role       = aws_iam_role.monitoring.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchReadOnlyAccess"
}

import {
  to = aws_iam_instance_profile.monitoring
  id = "healthassistant-monitoring-role"
}

resource "aws_iam_instance_profile" "monitoring" {
  name = "healthassistant-monitoring-role"
  role = aws_iam_role.monitoring.name
}

# ------------------------------------------------------------------------------
# 2. 모니터링 EC2 인스턴스 (healthassistant-monitoring)
# ------------------------------------------------------------------------------
resource "aws_instance" "monitoring" {
  ami                         = "ami-0e4ab31f1847c850c" # Ubuntu 24.04 LTS
  instance_type               = "t3.small"
  key_name                    = "goorm-monitor"
  subnet_id                   = aws_subnet.public_a.id # subnet-0cada00e5c0c11e0d
  associate_public_ip_address = true
  vpc_security_group_ids      = [aws_security_group.monitoring.id]
  iam_instance_profile        = aws_iam_instance_profile.monitoring.name

  # 테라폼 코드 레벨 삭제 방지 보호
  # (실수로 terraform destroy 실행 시 삭제 거부)
  # disable_api_termination = false

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 20
    delete_on_termination = true
  }

  tags = {
    Name = "healthassistant-monitoring"
  }

  lifecycle {
    prevent_destroy = true
    ignore_changes = [
      ami,
      user_data,
      user_data_replace_on_change
    ]
  }
}

# ------------------------------------------------------------------------------
# 3. 모니터링 EC2 고정 탄력적 IP (EIP)
#    EC2 중지/재시작 시 퍼블릭 IP 변동 방지 및 ALB Actuator 화이트리스트 기준 IP 고정
# ------------------------------------------------------------------------------
resource "aws_eip" "monitoring" {
  domain   = "vpc"
  instance = aws_instance.monitoring.id

  tags = {
    Name = "healthassistant-monitoring-eip"
  }
}

