# ==============================================================================
# HealthAssistant 데이터베이스 (RDS PostgreSQL) 정의
#
# 구성 요소:
# 1. DB 서브넷 그룹 (aws_db_subnet_group.rds_private)
#    - RDS가 위치할 프라이빗 서브넷(Private Subnet A, C) 2개를 묶어 지정합니다.
# 2. RDS 인스턴스 (aws_db_instance.main)
#    - PostgreSQL 18.3 / db.t3.micro 인스턴스로, 완전 격리된 프라이빗 DB입니다.
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. RDS 프라이빗 서브넷 그룹
# 역할: AWS RDS는 고가용성(HA)을 위해 서로 다른 가용영역의 서브넷 2개 이상을 필수로 요구합니다.
# ------------------------------------------------------------------------------
resource "aws_db_subnet_group" "rds_private" {
  name        = "rds-private-subnet-group"
  description = "rds-private-subnet-group"

  # network.tf에서 선언한 2개의 프라이빗 서브넷을 테라폼 변수로 직접 참조
  subnet_ids = [
    aws_subnet.private_a.id,
    aws_subnet.private_c.id
  ]

  tags = {
    Name = "rds-private-subnet-group"
  }
}

import {
  to = aws_db_subnet_group.rds_private
  id = "rds-private-subnet-group"
}

variable "db_master_password" {
  type        = string
  sensitive   = true
  default     = null
  description = "RDS 초기 생성·복구 시 주입하는 마스터 비밀번호 (TF_VAR_db_master_password 환경변수 사용, Git 저장 금지)"
}

# ------------------------------------------------------------------------------
# 2. RDS PostgreSQL 인스턴스 (goormdb-private)
# 역할: 회원 계정, 건강 분석 기록, 에러 로그 등이 저장되는 핵심 영구 저장소입니다.
# ------------------------------------------------------------------------------
resource "aws_db_instance" "main" {
  identifier        = "goormdb-private"
  engine            = "postgres"
  engine_version    = "18.3"
  instance_class    = "db.t3.micro"
  allocated_storage = 20
  storage_type      = "gp2"
  storage_encrypted = true

  db_name  = "healthassistant"
  username = "goorm"
  password = var.db_master_password
  port     = 5432

  # 외부 인터넷에서 직접 접속 불가 (완전 격리)
  publicly_accessible = false

  # 네트워크 & 방화벽 연결 (테라폼 변수 참조)
  db_subnet_group_name   = aws_db_subnet_group.rds_private.name
  vpc_security_group_ids = [aws_security_group.rds.id]

  # 백업 및 유지관리 설정
  backup_retention_period    = 7
  backup_window              = "15:08-15:38"
  maintenance_window         = "mon:15:42-mon:16:12"
  copy_tags_to_snapshot      = true
  auto_minor_version_upgrade = true
  skip_final_snapshot        = true

  # CloudWatch 로그 내보내기 (PostgreSQL 에러 로그 및 업그레이드 로그 실시간 수집)
  enabled_cloudwatch_logs_exports = ["postgresql", "upgrade"]

  # ⚠️ 안전장치: 실수로 terraform destroy를 실행해도 DB 삭제 방지
  lifecycle {
    prevent_destroy = true
    ignore_changes  = [password]
  }

  tags = {
    Name = "goormdb-private"
  }
}
