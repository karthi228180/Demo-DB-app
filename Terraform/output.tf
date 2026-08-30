output "vpc_id" {
  description = "ID of the VPC"
  value       = aws_vpc.main.id
}

output "public_subnet_ids" {
  description = "IDs of the public subnets"
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "IDs of the private subnets"
  value       = aws_subnet.private[*].id
}


output "ec2_instance_ids" {
  description = "IDs of the application EC2 instances"
  value       = aws_instance.app[*].id
}

output "ec2_private_ips" {
  description = "Private IPs of the application EC2 instances"
  value       = aws_instance.app[*].private_ip
}

output "alb_dns_name" {
  description = "Public DNS name of the load balancer - use this to access the app"
  value       = aws_lb.app.dns_name
}

output "alb_zone_id" {
  description = "Hosted zone ID of the ALB (useful for Route53 alias records)"
  value       = aws_lb.app.zone_id
}

output "rds_endpoint" {
  description = "Connection endpoint for the RDS PostgreSQL instance"
  value       = aws_db_instance.postgres.endpoint
}

output "rds_db_name" {
  description = "Name of the initial database created on RDS"
  value       = aws_db_instance.postgres.db_name
}
