output "vpc_id" {
  value = aws_vpc.main.id
}

output "public_subnets" {
  value = aws_subnet.public[*].id
}

output "private_subnets" {
  value = aws_subnet.private[*].id
}

output "availability_zones" {
  value = local.azs
}

output "alb_dns_name" {
  value = aws_lb.web.dns_name
  description = "The domain name of the load balancer"
}

output "alb_url" {
  value = "http://${aws_lb.web.dns_name}"
}