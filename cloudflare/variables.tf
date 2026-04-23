# variables.tf
variable "cloudflare_api_token" {
  description = "Cloudflare API Token (cần quyền Zone:DNS:Edit)"
  type        = string
  sensitive   = true
}

variable "cloudflare_zone_id" {
  description = "Zone ID của tên miền trên Cloudflare"
  type        = string
}

# Danh sách A records
variable "a_records" {
  description = "Danh sách các A records cần tạo"
  type = list(object({
    name    = string        # Tên subdomain (ví dụ: www, api, @)
    content = string        # Địa chỉ IPv4
    proxied = optional(bool) # Bật/tắt proxy Cloudflare (mặc định: true)
    ttl     = optional(number) # TTL (mặc định: 1 - Auto)
  }))
  default = []
}

# Danh sách CNAME records
variable "cname_records" {
  description = "Danh sách các CNAME records cần tạo"
  type = list(object({
    name    = string        # Tên subdomain (ví dụ: blog, ftp)
    content = string        # Tên miền đích
    proxied = optional(bool) # Bật/tắt proxy Cloudflare (mặc định: false)
    ttl     = optional(number) # TTL (mặc định: 1 - Auto)
  }))
  default = []
}