# ==============================================================================
# HealthAssistant VPC 라우팅 테이블 (Route Table)
# ==============================================================================

# ------------------------------------------------------------------------------
# VPC 기본 메인 라우팅 테이블 (0.0.0.0/0 -> IGW)
# ------------------------------------------------------------------------------
import {
  to = aws_route_table.main
  id = "rtb-090d051c4d89f2807"
}

resource "aws_route_table" "main" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = "healthassistant-main-rt"
  }
}
