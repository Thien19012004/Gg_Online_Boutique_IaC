# main.tf
terraform {
  required_version = ">= 1.0.0"
  required_providers {
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 5.0"
    }
  }
  backend "s3" {
    bucket         = "terraform-state-thesis-137763692774"
    key            = "cloudflare/terraform.tfstate"
    region         = "ap-southeast-1"
    encrypt        = true
  }
}

provider "cloudflare" {
  api_token = var.cloudflare_api_token
}

# Tạo A records từ danh sách a_records
resource "cloudflare_dns_record" "a_records" {
  for_each = { for idx, record in var.a_records : idx => record }

  zone_id = var.cloudflare_zone_id
  name    = each.value.name
  content = each.value.content
  type    = "A"
  proxied = try(each.value.proxied, true)  # Mặc định là true nếu không chỉ định
  ttl     = try(each.value.ttl, 1)          # Mặc định là 1 (Auto)
}

# Tạo CNAME records từ danh sách cname_records
resource "cloudflare_dns_record" "cname_records" {
  for_each = { for idx, record in var.cname_records : idx => record }

  zone_id = var.cloudflare_zone_id
  name    = each.value.name
  content = each.value.content
  type    = "CNAME"
  proxied = try(each.value.proxied, false) # Mặc định là false cho CNAME
  ttl     = try(each.value.ttl, 1)
}