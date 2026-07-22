variable "aws_region" {
  default = "us-east-2"
}

variable "instance_type" {
  default = "t3.micro"
}

variable "key_name" {
  description = "Existing EC2 Key Pair"
  default     = "myapp-key-pair"
}

variable "server_port" {
  description = "The port the server will use for HTTP requests"
  default = 80
}

variable "my_IP" {
  description = "My laptop ip address"
  default = "149.40.50.114/32"
}