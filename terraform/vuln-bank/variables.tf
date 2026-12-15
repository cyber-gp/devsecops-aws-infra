variable "aws_region" {
  description = "AWS region"
  type        = string
}

variable "project_name" {
  description = "Project name used in resource naming"
  type        = string
  default     = "vuln-bankapp"
}

variable "environment" {
  description = "Environment name (test, staging, prod)"
  type        = string
}

variable "vpc_cidr" {
  description = "VPC CIDR block"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_az1_cidr" {
  type    = string
  default = "10.0.1.0/24"
}

variable "public_subnet_az2_cidr" {
  type    = string
  default = "10.0.2.0/24"
}

variable "private_app_subnet_az1_cidr" {
  type    = string
  default = "10.0.3.0/24"
}

variable "private_app_subnet_az2_cidr" {
  type    = string
  default = "10.0.4.0/24"
}

variable "domain_name" {
  description = "Route 53 hosted zone and ACM primary domain (register and delegate NS)"
  type        = string
}

variable "record_name" {
  description = "DNS record prefix (app.example.com when record_name is app)"
  type        = string
}

variable "instance_type" {
  type    = string
  default = "t3.medium"
}

variable "ebs_size_gb" {
  type    = number
  default = 30
}

variable "app_repo_url" {
  description = "Repo cloned on EC2 at deploy time (app is vendored in this repo under app_subdir)"
  type        = string
  default     = "https://github.com/cyber-gp/devsecops-aws-infra.git"
}

variable "app_repo_branch" {
  type    = string
  default = "main"
}

variable "app_install_dir" {
  description = "Directory on EC2 where this repository is cloned"
  type        = string
  default     = "/opt/vuln-bank"
}

variable "app_subdir" {
  description = "Subdirectory of the cloned repo containing the application (Dockerfile/docker-compose.yml)"
  type        = string
  default     = "vuln-bank-main"
}

variable "health_check_path" {
  description = "ALB target-group health check path (must match the app's health endpoint)"
  type        = string
  default     = "/healthz"
}

variable "db_name" {
  description = "PostgreSQL database name (non-sensitive; set in TFC or tfvars)"
  type        = string
  default     = "vulnerable_bank"
}

variable "db_user" {
  description = "PostgreSQL username (non-sensitive; set in TFC or tfvars)"
  type        = string
}

variable "db_host" {
  description = "Database host as seen by the app container (Docker Compose service name)"
  type        = string
  default     = "db"
}

variable "db_port" {
  description = "PostgreSQL port"
  type        = string
  default     = "5432"
}

variable "db_password" {
  description = "PostgreSQL password — set only in Terraform Cloud as a sensitive workspace variable"
  type        = string
  sensitive   = true
}

variable "deepseek_api_key" {
  description = "Optional DeepSeek API key — set in Terraform Cloud as a sensitive workspace variable (empty for mock mode)"
  type        = string
  sensitive   = true
  default     = ""
}
