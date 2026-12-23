output "vpn_sftp_gateway_public_ip" {
  description = "IP Público do Gateway Amazon Linux 2023"
  value       = aws_eip.gateway_eip.public_ip
}

output "quickbooks_instance_id" {
  description = "ID da instância Windows Server (usado pelo GitHub Actions / SSM)"
  value       = aws_instance.quickbooks_server.id
}

output "quickbooks_private_ip" {
  description = "IP Privado do Windows Server 2022"
  value       = aws_instance.quickbooks_server.private_ip
}

output "download_ovpn_command" {
  description = "Comando SCP para baixar o perfil OpenVPN já pronto do servidor"
  value       = "scp -i seu-keypair.pem ec2-user@${aws_eip.gateway_eip.public_ip}:~/contador1.ovpn ."
}
