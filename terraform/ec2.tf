# ==========================================
# Recherche de l'AMI Ubuntu Server 24.04 LTS
# ==========================================

data "aws_ami" "ubuntu" {
  most_recent = true

  owners = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

# ==========================================
# Configuration des serveurs EC2
# ==========================================

locals {
  servers = {

    web01 = {
      role          = "web"
      instance_type = var.web_instance_type
      subnet_id     = aws_subnet.private_a.id
      private_ip    = var.web_01_private_ip
      sg_id         = aws_security_group.web.id
      volume_size   = var.web_volume_size
    }

    web02 = {
      role          = "web"
      instance_type = var.web_instance_type
      subnet_id     = aws_subnet.private_b.id
      private_ip    = var.web_02_private_ip
      sg_id         = aws_security_group.web.id
      volume_size   = var.web_volume_size
    }

    monitoring = {
      role          = "monitoring"
      instance_type = var.monitoring_instance_type
      subnet_id     = aws_subnet.monitoring.id
      private_ip    = var.monitoring_private_ip
      sg_id         = aws_security_group.monitoring.id
      volume_size   = var.monitoring_volume_size
    }
  }
}

# ==========================================
# Création des trois instances EC2
# ==========================================

resource "aws_instance" "servers" {
  for_each = local.servers

  ami           = data.aws_ami.ubuntu.id
  instance_type = each.value.instance_type
  subnet_id     = each.value.subnet_id
  private_ip    = each.value.private_ip

  # Configuration réseau et sécurité

  associate_public_ip_address = false
  vpc_security_group_ids      = [each.value.sg_id]

  # Association du profil IAM

  iam_instance_profile = aws_iam_instance_profile.ec2_ssm.name

  # Configuration du stockage

  root_block_device {
    volume_type           = "gp3"
    volume_size           = each.value.volume_size
    encrypted             = true
    delete_on_termination = true
  }

  # Sécurisation des métadonnées

  metadata_options {
    http_endpoint = "enabled"
    http_tokens   = "required"
  }

  # Installation et activation de SSM Agent

  user_data = <<-BASH
    #!/bin/bash
    set -eu

    snap wait system seed.loaded

    if ! snap list amazon-ssm-agent >/dev/null 2>&1; then
      snap install amazon-ssm-agent --classic
    fi

    snap start --enable amazon-ssm-agent
  BASH

  # Identification des instances

  tags = {
    Name = "${var.project_name}-${each.key}"
    Role = each.value.role
  }

  # Dépendances réseau

  depends_on = [
    aws_route_table_association.private,
    aws_route_table_association.monitoring,
    aws_vpc_security_group_egress_rule.ec2_outbound
  ]
}