resource "aws_security_group" "alb" {
  name        = "${var.project_name}-alb"
  description = "Public HTTP load balancer"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-sg-alb"
  }
}

resource "aws_security_group" "web" {
  name        = "${var.project_name}-web"
  description = "Private Nginx servers"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-sg-web"
  }
}

resource "aws_security_group" "monitoring" {
  name        = "${var.project_name}-monitoring"
  description = "Private monitoring server"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name = "${var.project_name}-sg-monitoring"
  }
}

# ==================================================
# Autoriser les accès HTTP vers l'ALB
# ==================================================

resource "aws_vpc_security_group_ingress_rule" "public_http" {
  security_group_id = aws_security_group.alb.id

  cidr_ipv4   = "0.0.0.0/0"
  ip_protocol = "tcp"
  from_port   = 80
  to_port     = 80

  description = "Public HTTP demo"
}

# ==================================================
# Définition des communications internes
# ==================================================

locals {
  internal_flows = {

    alb_to_nginx = {
      source      = aws_security_group.alb.id
      destination = aws_security_group.web.id
      port        = 80
    }

    prometheus_to_node_exporter = {
      source      = aws_security_group.monitoring.id
      destination = aws_security_group.web.id
      port        = var.node_exporter_port
    }

    alloy_to_loki = {
      source      = aws_security_group.web.id
      destination = aws_security_group.monitoring.id
      port        = var.loki_port
    }
  }
}


# ==================================================
# Création automatique des règles sortantes internes
# ==================================================

resource "aws_vpc_security_group_egress_rule" "internal" {
  for_each = local.internal_flows

  security_group_id            = each.value.source
  referenced_security_group_id = each.value.destination

  ip_protocol = "tcp"
  from_port   = each.value.port
  to_port     = each.value.port

  description = each.key
}

# ==================================================
# Création automatique des règles entrantes internes
# ==================================================

resource "aws_vpc_security_group_ingress_rule" "internal" {
  for_each = local.internal_flows

  security_group_id            = each.value.destination
  referenced_security_group_id = each.value.source

  ip_protocol = "tcp"
  from_port   = each.value.port
  to_port     = each.value.port

  description = each.key
}

# ==================================================
# Autoriser les tests HTTP de Blackbox Exporter
# ==================================================

resource "aws_vpc_security_group_ingress_rule" "blackbox_to_nginx" {
  security_group_id            = aws_security_group.web.id
  referenced_security_group_id = aws_security_group.monitoring.id

  ip_protocol = "tcp"
  from_port   = 80
  to_port     = 80

  description = "Blackbox HTTP probes"
}

# ==================================================
# Autoriser les communications sortantes des EC2
# ==================================================

locals {
  ec2_outbound = {

    web_http = {
      sg   = aws_security_group.web.id
      port = 80
    }

    web_https = {
      sg   = aws_security_group.web.id
      port = 443
    }

    monitoring_http = {
      sg   = aws_security_group.monitoring.id
      port = 80
    }

    monitoring_https = {
      sg   = aws_security_group.monitoring.id
      port = 443
    }

    monitoring_smtp = {
      sg   = aws_security_group.monitoring.id
      port = 587
    }
  }
}

resource "aws_vpc_security_group_egress_rule" "ec2_outbound" {
  for_each = local.ec2_outbound

  security_group_id = each.value.sg

  cidr_ipv4   = "0.0.0.0/0"
  ip_protocol = "tcp"
  from_port   = each.value.port
  to_port     = each.value.port

  description = each.key
}



