# ==========================================
# Création du VPC
# ==========================================

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${var.project_name}-vpc"
  }
}

# ==========================================
# Sous-réseau public A
# ==========================================

resource "aws_subnet" "public_a" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.public_subnet_a_cidr
  availability_zone       = var.az_a
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.project_name}-public-a"
    Type = "Public"
  }
}

# ==========================================
# Sous-réseau public B
# ==========================================

resource "aws_subnet" "public_b" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.public_subnet_b_cidr
  availability_zone       = var.az_b
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.project_name}-public-b"
    Type = "Public"
  }
}

# ==========================================
# Sous-réseau privé A - Serveur Web 01
# ==========================================

resource "aws_subnet" "private_a" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.private_subnet_a_cidr
  availability_zone       = var.az_a
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.project_name}-private-a"
    Type = "Private"
  }
}

# ==========================================
# Sous-réseau privé B - Serveur Web 02
# ==========================================

resource "aws_subnet" "private_b" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.private_subnet_b_cidr
  availability_zone       = var.az_b
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.project_name}-private-b"
    Type = "Private"
  }
}

# ==========================================
# Sous-réseau privé de supervision
# ==========================================

resource "aws_subnet" "monitoring" {
  vpc_id                  = aws_vpc.main.id
  cidr_block              = var.monitoring_subnet_cidr
  availability_zone       = var.az_a
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.project_name}-monitoring"
    Type = "Monitoring"
  }
}