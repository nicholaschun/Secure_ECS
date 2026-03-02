variable "aws_region" {
  description = "AWS region"
  default     = "us-east-1"
}

variable "project_name" {
  description = "One Africa Main"
  default     = "one-africa-main-staging"
}

variable "vpc_cidr" {
  description = "CIDR block for VPC"
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets"
  default     = ["10.0.1.0/24", "10.0.2.0/24"]
}

variable "private_subnet_cidrs" {
  description = "CIDR blocks for private subnets"
  default     = ["10.0.3.0/24", "10.0.4.0/24"]
}

variable "container_image" {
  description = "Docker image for the Node.js application"
  default     = "one-africa-main-staging"
}

variable "container_port" {
  description = "Port the container listens on"
  default     = 3000
}

variable "acm_certificate_arn" {
  description = "ARN of the ACM certificate for HTTPS"
  default = "arn:aws:acm:us-east-1:943812324903:certificate/3572dc86-a9f0-4cc4-ad26-312357d379d9"
  type        = string
}
