provider "aws" {
  region = var.aws_region
}

# Get all Availability Zones
data "aws_availability_zones" "available" {
  state = "available"
}

# Find latest Amazon Linus Image
data "aws_ami" "amazon_linux" {

  most_recent = true

  owners = ["amazon"]

  filter {
    name = "name"

    values = [
      "al2023-ami-*-x86_64"
    ]
  }
}

# create VPC
resource "aws_vpc" "main" {

  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "demo-vpc"
  }
}

# Internet Gateway
resource "aws_internet_gateway" "igw" {

  vpc_id = aws_vpc.main.id

  tags = {
    Name = "demo-igw"
  }
}

# Automatically generate CIDR blocks for each subnet
locals {

  azs = data.aws_availability_zones.available.names

  public_subnet_cidrs = [
    for i in range(length(local.azs)) :
    cidrsubnet(aws_vpc.main.cidr_block, 8, i)
  ]

  private_subnet_cidrs = [
    for i in range(length(local.azs)) :
    cidrsubnet(aws_vpc.main.cidr_block, 8, i + 100)
  ]
}

# Public subnets
resource "aws_subnet" "public" {

  count = length(local.azs)

  vpc_id                  = aws_vpc.main.id
  availability_zone       = local.azs[count.index]
  cidr_block              = local.public_subnet_cidrs[count.index]
  map_public_ip_on_launch = true

  tags = {
    Name = "public-${local.azs[count.index]}"
    Type = "Public"
  }
}

# Private subnets
resource "aws_subnet" "private" {

  count = length(local.azs)

  vpc_id            = aws_vpc.main.id
  availability_zone = local.azs[count.index]
  cidr_block        = local.private_subnet_cidrs[count.index]

  tags = {
    Name = "private-${local.azs[count.index]}"
    Type = "Private"
  }
}

# Public Route Table
resource "aws_route_table" "public" {

  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"

    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name = "public-rt"
  }
}

# Associate Public subnets
resource "aws_route_table_association" "public" {

  count = length(local.azs)

  subnet_id = aws_subnet.public[count.index].id

  route_table_id = aws_route_table.public.id
}

# Elastic IP
resource "aws_eip" "nat" {

  domain = "vpc"

  tags = {
    Name = "nat-eip"
  }

  depends_on = [
    aws_internet_gateway.igw
  ]
}

# NAT Gateway
resource "aws_nat_gateway" "nat" {

  allocation_id = aws_eip.nat.id

  subnet_id = aws_subnet.public[0].id

  tags = {
    Name = "nat-gateway"
  }

  depends_on = [
    aws_internet_gateway.igw
  ]
}

# Private Route Table
resource "aws_route_table" "private" {

  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"

    nat_gateway_id = aws_nat_gateway.nat.id
  }

  tags = {
    Name = "private-rt"
  }
}

# Associate Private Subnets
resource "aws_route_table_association" "private" {

  count = length(local.azs)

  subnet_id = aws_subnet.private[count.index].id

  route_table_id = aws_route_table.private.id
}

# ALB Security Group
resource "aws_security_group" "alb" {
  name = "alb-sg"
  description = "Security group for Application Load Balancer"
  vpc_id = aws_vpc.main.id

# Allow inbound HTTP requets
  ingress {

    from_port = 80
    to_port = 80
    protocol = "tcp"

    cidr_blocks = [
      "0.0.0.0/0"
    ]
  }

# Optional HTTPS
  ingress {

    from_port = 443
    to_port = 443
    protocol = "tcp"

    cidr_blocks = [
      "0.0.0.0/0"
    ]
  }

  egress {

    from_port = 0
    to_port = 0
    protocol = "-1"

    cidr_blocks = [
      "0.0.0.0/0"
    ]
  }
}

# EC2 Security Group
resource "aws_security_group" "web" {
  name = "web-sg"
  description = "Security group for EC2 Instances"
  vpc_id = aws_vpc.main.id

  ingress {

    from_port = var.server_port
    to_port = var.server_port
    protocol = "tcp"

    security_groups = [
      aws_security_group.alb.id
    ]
  }

# SSH from your IP
  ingress {
    description = "SSH from my computer"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"

    cidr_blocks = [
      var.my_IP
    ]
  }

  egress {

    from_port = 0
    to_port = 0
    protocol = "-1"

    cidr_blocks = [
      "0.0.0.0/0"
    ]
  }
}

# Launch Template 
resource "aws_launch_template" "web" {

  name_prefix = "web-"

  image_id = data.aws_ami.amazon_linux.id

  instance_type = var.instance_type

  key_name = var.key_name

  vpc_security_group_ids = [
    aws_security_group.web.id
  ]

  user_data = base64encode (
    templatefile("${path.module}/userdata.sh", {
    server_port = var.server_port
  })
  )

  tag_specifications {

    resource_type = "instance"

    tags = {
      Name = "WebServer"
    }
  }
}

# Target Group
resource "aws_lb_target_group" "web" {

  name = "web-tg"

  port = var.server_port

  protocol = "HTTP"

  vpc_id = aws_vpc.main.id

  health_check {

    path = "/"

    protocol = "HTTP"

    matcher = "200"

    healthy_threshold = 2

    unhealthy_threshold = 2

    interval = 15

    timeout = 3
  }
}

# Application Load Balancer(It uses public subnets)
resource "aws_lb" "web" {

  name = "demo-alb"

  load_balancer_type = "application"

  internal = false

  security_groups = [
    aws_security_group.alb.id
  ]

  subnets = aws_subnet.public[*].id
}

# Listener
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.web.arn
  port = 80
  protocol = "HTTP"

  default_action {
    type = "forward"
    target_group_arn = aws_lb_target_group.web.arn
  }
}

# Auto Scaling Group
resource "aws_autoscaling_group" "web" {

  name = "web-asg"

  min_size = 2

  max_size = 10

  desired_capacity = 2

  vpc_zone_identifier = aws_subnet.private[*].id

  target_group_arns = [
    aws_lb_target_group.web.arn
  ]

  health_check_type = "ELB"

  health_check_grace_period = 300

  launch_template {

    id = aws_launch_template.web.id

    version = aws_launch_template.web.latest_version
  }

  tag {

    key = "Name"

    value = "WebServer"

    propagate_at_launch = true
  }
}


