# ==============================================================================
# 1. VPC (가상 사설 네트워크)
# ==============================================================================

# 기본 VPC (메인)
resource "aws_vpc" "main" {
  cidr_block           = "172.31.0.0/16"
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name = "healthassistant-vpc"
  }
}

import {
  to = aws_vpc.main
  id = "vpc-0ab5a605a25fbdc83"
}

# 보조 CIDR 블록 (172.32.0.0/16)
# 프라이빗 서브넷 및 일부 퍼블릭 서브넷이 이 대역에 속해 있습니다.
resource "aws_vpc_ipv4_cidr_block_association" "secondary_cidr" {
  vpc_id     = aws_vpc.main.id
  cidr_block = "172.32.0.0/16"
}

import {
  to = aws_vpc_ipv4_cidr_block_association.secondary_cidr
  id = "vpc-cidr-assoc-0bd55ec79ebf98bf9"
}

# ==============================================================================
# 2. 인터넷 게이트웨이 (Internet Gateway)
# ==============================================================================

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "goorm-test"
  }
}

import {
  to = aws_internet_gateway.main
  id = "igw-0e66bb91fa9d996ba"
}

# ==============================================================================
# 3. 서브넷 (Subnets)
# ==============================================================================

# ------------------------------------------------------------------------------
# 3-1. 프라이빗 서브넷 (RDS 등 내부 DB 위치)
# ------------------------------------------------------------------------------

# Private Subnet A (가용영역 ap-northeast-2a)
resource "aws_subnet" "private_a" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "172.32.100.0/24"
  availability_zone = "ap-northeast-2a"

  tags = {
    Name = "Private-Subnet-A"
  }

  depends_on = [aws_vpc_ipv4_cidr_block_association.secondary_cidr]
}

import {
  to = aws_subnet.private_a
  id = "subnet-0450368efc06875de"
}

# Private Subnet C (가용영역 ap-northeast-2c)
resource "aws_subnet" "private_c" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "172.32.200.0/24"
  availability_zone = "ap-northeast-2c"

  tags = {
    Name = "Private-Subnet-C"
  }

  depends_on = [aws_vpc_ipv4_cidr_block_association.secondary_cidr]
}

import {
  to = aws_subnet.private_c
  id = "subnet-01e4855e69c40667b"
}

# ------------------------------------------------------------------------------
# 3-2. 퍼블릭 서브넷 (ALB 및 ECS 컨테이너 위치)
# ------------------------------------------------------------------------------

# Public Subnet A (가용영역 ap-northeast-2a)
resource "aws_subnet" "public_a" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "172.32.0.0/20"
  availability_zone = "ap-northeast-2a"

  tags = {
    Name = "Public-Subnet-A"
  }

  depends_on = [aws_vpc_ipv4_cidr_block_association.secondary_cidr]
}

import {
  to = aws_subnet.public_a
  id = "subnet-0cada00e5c0c11e0d"
}

# Public Subnet B (가용영역 ap-northeast-2b)
resource "aws_subnet" "public_b" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "172.32.16.0/20"
  availability_zone = "ap-northeast-2b"

  tags = {
    Name = "Public-Subnet-B"
  }

  depends_on = [aws_vpc_ipv4_cidr_block_association.secondary_cidr]
}

import {
  to = aws_subnet.public_b
  id = "subnet-0f45ea726a2db878e"
}

# Public Subnet C (가용영역 ap-northeast-2c)
resource "aws_subnet" "public_c" {
  vpc_id            = aws_vpc.main.id
  cidr_block        = "172.31.0.0/16"
  availability_zone = "ap-northeast-2c"

  tags = {
    Name = "Public-Subnet-C"
  }
}

import {
  to = aws_subnet.public_c
  id = "subnet-0d04d1adcadd91d3b"
}
