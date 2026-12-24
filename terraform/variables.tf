# ==========================================
# Configuration générale du projet
# ==========================================

variable "project_name" {
  description = "Nom du projet"
  type        = string
  default     = "aws-infrastructure-monitoring"
}

variable "environment" {
  description = "Environnement de déploiement"
  type        = string
  default     = "Development"
}

# ==========================================
# Configuration du VPC
# ==========================================

variable "vpc_cidr" {
  description = "Plage d'adressage IPv4 du VPC"
  type        = string
  default     = "10.10.0.0/16"
}

# ==========================================
# Zones de disponibilité
# ==========================================

variable "az_a" {
  description = "Première zone de disponibilité"
  type        = string
  default     = "eu-west-3a"
}

variable "az_b" {
  description = "Deuxième zone de disponibilité"
  type        = string
  default     = "eu-west-3b"
}

# ==========================================
# Sous-réseaux publics
# ==========================================

variable "public_subnet_a_cidr" {
  description = "CIDR du sous-réseau public A"
  type        = string
  default     = "10.10.1.0/24"
}

variable "public_subnet_b_cidr" {
  description = "CIDR du sous-réseau public B"
  type        = string
  default     = "10.10.3.0/24"
}

# ==========================================
# Sous-réseaux privés
# ==========================================

variable "private_subnet_a_cidr" {
  description = "CIDR du sous-réseau privé A"
  type        = string
  default     = "10.10.2.0/24"
}

variable "private_subnet_b_cidr" {
  description = "CIDR du sous-réseau privé B"
  type        = string
  default     = "10.10.4.0/24"
}

# ==========================================
# Sous-réseau de supervision
# ==========================================

variable "monitoring_subnet_cidr" {
  description = "CIDR du sous-réseau de supervision"
  type        = string
  default     = "10.10.5.0/24"
}

# ==========================================
# Types des instances EC2
# ==========================================

variable "web_instance_type" {
  description = "Type des instances Web"
  type        = string
  default     = "t3.micro"
}

variable "monitoring_instance_type" {
  description = "Type de l'instance de supervision"
  type        = string
  default     = "t3.small"
}

# ==========================================
# Adresses IP privées des serveurs
# ==========================================

variable "web_01_private_ip" {
  description = "Adresse IP privée du serveur Web 01"
  type        = string
  default     = "10.10.2.10"
}

variable "web_02_private_ip" {
  description = "Adresse IP privée du serveur Web 02"
  type        = string
  default     = "10.10.4.10"
}

variable "monitoring_private_ip" {
  description = "Adresse IP privée du serveur Monitoring"
  type        = string
  default     = "10.10.5.10"
}

# ==========================================
# Configuration du stockage EBS
# ==========================================

variable "web_volume_size" {
  description = "Taille du volume EBS des serveurs Web en Gio"
  type        = number
  default     = 10
}

variable "monitoring_volume_size" {
  description = "Taille du volume EBS de supervision en Gio"
  type        = number
  default     = 20
}

# ==========================================
# Configuration de la supervision
# ==========================================

variable "node_exporter_port" {
  description = "Port TCP de Node Exporter"
  type        = number
  default     = 9100
}

variable "loki_port" {
  description = "Port TCP de Grafana Loki"
  type        = number
  default     = 3100
}