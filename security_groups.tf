# ==============================================================================
# HealthAssistant 보안 그룹 (Security Groups) 정의
#
# 구조 요약:
# [인터넷] 
#    ↓ (80, 443 허용)
# [ALB (alb_sg)] 
#    ↓ (8080 허용)
# [Backend ECS (backend_sg)]
#    ↓ (5432 허용)
# [RDS PostgreSQL (rds_sg)]
#
# [독립 모니터링 EC2 (monitoring_sg)] : 22(SSH), 9090(Prometheus), 3000(Grafana) 허용
# [분석 워커 ECS (worker_sg)] : 내부 SQS 폴링 전용 (인바운드 불필요)
# ==============================================================================

# ------------------------------------------------------------------------------
# 1. ALB(Application Load Balancer) 보안 그룹
# 역할: 인터넷 사용자로부터 HTTP(80), HTTPS(443) 트래픽을 수신합니다.
# ------------------------------------------------------------------------------
resource "aws_security_group" "alb" {
  name        = "alb-sg"
  description = "alb-sg"
  vpc_id      = aws_vpc.main.id

  # HTTP 인바운드 허용 (80)
  ingress {
    description = "Allow HTTP from everywhere"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # HTTPS 인바운드 허용 (443)
  ingress {
    description = "Allow HTTPS from everywhere"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # 모든 아웃바운드 허용
  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "alb-sg"
  }
}

# ------------------------------------------------------------------------------
# 2. Backend ECS Fargate 보안 그룹
# 역할: ALB로부터 오는 8080 포트 트래픽만 허용하여 보안을 유지합니다.
# ------------------------------------------------------------------------------
resource "aws_security_group" "backend" {
  name        = "sg_backend"
  description = "allow 4 protocol"
  vpc_id      = aws_vpc.main.id

  # ALB 보안 그룹으로부터의 8080 포트 인바운드만 허용 (보안 베스트 프랙티스)
  ingress {
    description     = "Allow 8080 from ALB only"
    from_port       = 8080
    to_port         = 8080
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  # 관리용 SSH (기존 AWS 설정 유지)
  ingress {
    description = "SSH access"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # 모든 아웃바운드 허용 (RDS 통신, SQS 메시지 전송, 외부 인터넷 통신)
  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "sg_backend"
  }
}

# ------------------------------------------------------------------------------
# 3. RDS (PostgreSQL) 보안 그룹
# 역할: 백엔드 서버(sg_backend)로부터 오는 5432 포트 DB 접속만 허용합니다.
# ------------------------------------------------------------------------------
resource "aws_security_group" "rds" {
  name        = "RDS-PostgreSQL"
  description = "backendEC2 to RDS"
  vpc_id      = aws_vpc.main.id

  # Backend 보안 그룹으로부터의 PostgreSQL 포트(5432) 인바운드만 허용
  ingress {
    description     = "PostgreSQL from Backend ECS"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.backend.id]
  }

  # 아웃바운드 허용
  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "RDS-PostgreSQL"
  }
}

# ------------------------------------------------------------------------------
# 4. 분석 워커 (Analysis Worker ECS Fargate) 보안 그룹
# 역할: 외부에서 들어오는 요청을 직접 받지 않고, SQS를 Polling하여 작업하므로 인바운드가 없습니다.
# ------------------------------------------------------------------------------
resource "aws_security_group" "worker" {
  name        = "healthassistant-worker-sg"
  description = "Security group for analysis worker"
  vpc_id      = aws_vpc.main.id

  # 인바운드 룰 없음 (SQS Polling 방식이므로 외부에서 들어오는 연결 차단)

  # 아웃바운드 허용 (SQS 큐 수신 및 분석 완료 후 RDS/API 통신)
  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "healthassistant-worker-sg"
  }
}

# ------------------------------------------------------------------------------
# 5. 모니터링 EC2 (Prometheus + Grafana) 보안 그룹
# 역할: 모니터링 관리 콘솔(Grafana:3000, Prometheus:9090) 및 SSH(22) 접속을 허용합니다.
# ------------------------------------------------------------------------------
resource "aws_security_group" "monitoring" {
  name        = "monitoring-sg"
  description = "launch-wizard-1 created 2026-10-16T05:38:11.715Z"
  vpc_id      = aws_vpc.main.id

  # SSH 원격 접속 (22)
  ingress {
    description = "SSH access"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Prometheus 웹 콘솔 접속 (9090)
  ingress {
    description = "Prometheus UI"
    from_port   = 9090
    to_port     = 9090
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Grafana 대시보드 웹 접속 (3000)
  ingress {
    description = "Grafana Dashboard"
    from_port   = 3000
    to_port     = 3000
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # 모든 아웃바운드 허용 (백엔드 Actuator 메트릭 스크래핑 및 AWS API 조회)
  egress {
    description = "Allow all outbound traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "monitoring-sg"
  }
}

# ==============================================================================
# 기존 AWS 자원 매핑 (Import Blocks)
# 테라폼이 새 자원을 생성하지 않고 기존 AWS 자원을 인식하도록 연결합니다.
# ==============================================================================

import {
  to = aws_security_group.alb
  id = "sg-0c4069ebf11daefe4"
}

import {
  to = aws_security_group.backend
  id = "sg-05d7cb01fc032bfab"
}

import {
  to = aws_security_group.rds
  id = "sg-0d922d5094c7658cb"
}

import {
  to = aws_security_group.worker
  id = "sg-0cd7cb7dc8059851b"
}

import {
  to = aws_security_group.monitoring
  id = "sg-02a65c344f861a6f6"
}

