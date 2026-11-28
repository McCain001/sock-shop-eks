variable "project" {
  type    = string
  default = "ha-web"
}

variable "region" {
  type    = string
  default = "us-east-1"
}

variable "vpc_cidr" {
  type    = string
  default = "10.20.0.0/16"
}

variable "instance_count" {
  description = "web servers, spread across the two AZs"
  type        = number
  default     = 5
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}

variable "domain_name" {
  description = "full hostname for the site, e.g. web.example.com"
  type        = string
}

variable "hosted_zone" {
  description = "existing Route 53 public hosted zone, e.g. example.com"
  type        = string
}

variable "admin_cidr" {
  description = "your public IP in CIDR form, only this can SSH in. curl ifconfig.me"
  type        = string
}

variable "ssh_public_key_path" {
  type    = string
  default = "~/.ssh/id_ed25519.pub"
}

variable "ssh_private_key_path" {
  description = "only used to write the ansible inventory"
  type        = string
  default     = "~/.ssh/id_ed25519"
}
