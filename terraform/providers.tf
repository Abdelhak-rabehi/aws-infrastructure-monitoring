provider "aws" {
  region = "eu-west-3"

  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "Terraform"
      Owner       = "Abdelhak-Rabehi"
    }
  }
}