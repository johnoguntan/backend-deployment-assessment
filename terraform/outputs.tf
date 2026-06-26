# =============================================================================
# outputs.tf — Values surfaced after `terraform apply`
# =============================================================================

output "vpc_id" {
  description = "ID of the StartupTech VPC."
  value       = aws_vpc.main.id
}

output "alb_dns_name" {
  description = "Public DNS name of the Application Load Balancer."
  value       = aws_lb.app.dns_name
}

output "bastion_public_ip" {
  description = "Elastic IP of the bastion host (use this to SSH in)."
  value       = aws_eip.bastion.public_ip
}

output "backend_private_ip" {
  description = "Private IP of the backend server."
  value       = aws_instance.backend.private_ip
}

output "mongodb_private_ip" {
  description = "Private IP of the dedicated MongoDB server."
  value       = aws_instance.mongodb.private_ip
}

# --- Convenience: ready-to-paste SSH commands ---
output "ssh_to_bastion" {
  description = "Command to SSH into the bastion host."
  value       = "ssh -i ${var.public_key_path == "" ? "<your-key>" : trimsuffix(var.public_key_path, ".pub")} ec2-user@${aws_eip.bastion.public_ip}"
}

output "ssh_to_backend_via_bastion" {
  description = "Command to SSH into the backend through the bastion (ProxyJump)."
  value       = "ssh -i ${trimsuffix(var.public_key_path, ".pub")} -J ec2-user@${aws_eip.bastion.public_ip} ec2-user@${aws_instance.backend.private_ip}"
}
