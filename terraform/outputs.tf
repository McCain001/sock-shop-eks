output "site_url" {
  value = "https://${var.domain_name}"
}

output "alb_dns_name" {
  value = aws_lb.web.dns_name
}

output "web_public_ips" {
  value = aws_instance.web[*].public_ip
}

output "instances_per_az" {
  value = { for i in aws_instance.web : i.tags.Name => i.availability_zone }
}

# writes ansible/inventory/hosts.ini so there's no copy/pasting IPs
resource "local_file" "ansible_inventory" {
  filename        = "${path.module}/../ansible/inventory/hosts.ini"
  file_permission = "0644"
  content = templatefile("${path.module}/templates/hosts.ini.tftpl", {
    hosts    = { for i in aws_instance.web : i.tags.Name => { ip = i.public_ip, az = i.availability_zone } }
    key_path = pathexpand(var.ssh_private_key_path)
    domain   = var.domain_name
    vpc_cidr = var.vpc_cidr
  })
}
