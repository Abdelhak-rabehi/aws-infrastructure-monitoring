# ==========================================
# Identifiant du VPC
# ==========================================

output "vpc_id" {
  description = "Identifiant du VPC"
  value       = aws_vpc.main.id
}

# ==========================================
# DNS de l'Application Load Balancer
# ==========================================

output "alb_dns" {
  description = "Nom DNS du Load Balancer"
  value       = aws_lb.web.dns_name
}

# ==========================================
# Nom du bucket S3 pour Ansible
# ==========================================

output "ansible_bucket" {
  description = "Nom du bucket S3 pour Ansible"
  value       = aws_s3_bucket.ansible.id
}

# ==========================================
# Informations des instances EC2
# ==========================================

output "instances" {
  description = "Identifiants et adresses IP privées des instances EC2"

  value = {
    for name, vm in aws_instance.servers : name => {
      id         = vm.id
      private_ip = vm.private_ip
    }
  }
}

# ==========================================
# Génération automatique de l'inventaire Ansible
# ==========================================

output "ansible_inventory" {
  description = "Inventaire Ansible généré dynamiquement"

  value = yamlencode({
    all = {
      vars = {
        ansible_connection          = "amazon.aws.aws_ssm"
        ansible_aws_ssm_region      = aws_s3_bucket.ansible.region
        ansible_aws_ssm_bucket_name = aws_s3_bucket.ansible.id
        ansible_python_interpreter  = "/usr/bin/python3"
        ansible_become              = true
      }

      children = {

        webservers = {
          hosts = {
            for name, vm in aws_instance.servers : name => {
              ansible_host = vm.id
              private_ip   = vm.private_ip
            } if local.servers[name].role == "web"
          }
        }

        monitoring = {
          hosts = {
            monitor01 = {
              ansible_host = aws_instance.servers["monitoring"].id
              private_ip   = aws_instance.servers["monitoring"].private_ip
            }
          }
        }

      }
    }
  })
}