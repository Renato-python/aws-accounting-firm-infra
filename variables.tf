variable "aws_region" {
  description = "Região AWS"
  type        = string
  default     = "us-east-1"
}

variable "key_pair_name" {
  description = "Nome do Key Pair existente na AWS"
  type        = string
}

variable "office_public_ip" {
  description = "IP público do escritório físico no formato CIDR (ex: 203.0.113.10/32)"
  type        = string
  default     = "0.0.0.0/0"
}

variable "sftp_password" {
  description = "Senha do usuário SFTP cliente_fiscal"
  type        = string
  sensitive   = true
  default     = "FiscalCloud2026!"
}

variable "windows_user_password" {
  description = "Senha do usuário contador1 no Windows Server"
  type        = string
  sensitive   = true
  default     = "Contabil@2026"
}
