# ==========================================
# Définition des sous-réseaux par zone
# ==========================================

locals {
  subnets_par_zone = {
    a = {
      public_id  = aws_subnet.public_a.id
      private_id = aws_subnet.private_a.id
    }

    b = {
      public_id  = aws_subnet.public_b.id
      private_id = aws_subnet.private_b.id
    }
  }
}

# ==========================================
# Internet Gateway
# ==========================================

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-igw"
  }
}

# ==========================================
# Table de routage publique
# ==========================================

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = "${var.project_name}-rt-public"
  }
}

# ==========================================
# Association des sous-réseaux publics
# ==========================================

resource "aws_route_table_association" "public" {
  for_each = local.subnets_par_zone

  subnet_id      = each.value.public_id
  route_table_id = aws_route_table.public.id
}

# ==========================================
# Création des deux Elastic IP
# ==========================================

resource "aws_eip" "nat" {
  for_each = local.subnets_par_zone
  domain   = "vpc"

  tags = {
    Name = "${var.project_name}-eip-nat-${each.key}"
  }
}

# ==========================================
# Création des deux NAT Gateways
# ==========================================

resource "aws_nat_gateway" "public" {
  for_each = local.subnets_par_zone

  allocation_id     = aws_eip.nat[each.key].id
  subnet_id         = each.value.public_id
  connectivity_type = "public"

  depends_on = [aws_route_table_association.public]

  tags = {
    Name = "${var.project_name}-nat-${each.key}"
  }
}

# ==========================================
# Tables de routage privées
# ==========================================

resource "aws_route_table" "private" {
  for_each = local.subnets_par_zone

  vpc_id = aws_vpc.main.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.public[each.key].id
  }

  tags = {
    Name = "${var.project_name}-rt-private-${each.key}"
  }
}

# ==========================================
# Association des sous-réseaux privés
# ==========================================

resource "aws_route_table_association" "private" {
  for_each = local.subnets_par_zone

  subnet_id      = each.value.private_id
  route_table_id = aws_route_table.private[each.key].id
}

# ==========================================
# Association du sous-réseau Monitoring
# ==========================================

resource "aws_route_table_association" "monitoring" {
  subnet_id      = aws_subnet.monitoring.id
  route_table_id = aws_route_table.private["a"].id
}