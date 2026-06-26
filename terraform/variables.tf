# =============================================================================
# variables.tf — Input variables for the StartupTech backend infrastructure
# =============================================================================

variable "aws_region" {
  description = "AWS region in which to provision all resources."
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Name prefix applied to all resource tags and names."
  type        = string
  default     = "startuptech"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "instance_type" {
  description = "EC2 instance type used for the bastion, backend and MongoDB hosts."
  type        = string
  default     = "t3.micro"
}

variable "my_ip" {
  description = "Your current public IP in CIDR notation (e.g. 203.0.113.10/32). Used to restrict SSH access to the bastion host. Find it with: curl -s https://checkip.amazonaws.com"
  type        = string

  validation {
    condition     = can(cidrhost(var.my_ip, 0))
    error_message = "my_ip must be valid CIDR notation, for example 203.0.113.10/32."
  }
}

variable "key_name" {
  description = "Name of the EC2 key pair to create and attach to all instances."
  type        = string
  default     = "startuptech-key"
}

variable "public_key_path" {
  description = "Path to the SSH public key uploaded to AWS for instance access. Generate one with: ssh-keygen -t ed25519 -f ~/.ssh/startuptech-key"
  type        = string
  default     = "~/.ssh/startuptech-key.pub"
}
