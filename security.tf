resource "aws_security_group" "gateway_sg" {
  name        = "accounting-vpn-sftp-sg"
  description = "Libera porta 1194/UDP (OpenVPN) e 22/TCP (SFTP Seguro)"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "OpenVPN Tunnel UDP 1194"
    from_port   = 1194
    to_port     = 1194
    protocol    = "udp"
    cidr_blocks = [var.office_public_ip]
  }

  ingress {
    description = "SFTP Seguro Clientes e Admin"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "accounting-gateway-sg" }
}

resource "aws_security_group" "quickbooks_sg" {
  name        = "accounting-quickbooks-sg"
  description = "Aceita RDP Interno (3389/TCP) apenas vindo do Gateway VPN"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "RDP Interno via VPN Gateway"
    from_port       = 3389
    to_port         = 3389
    protocol        = "tcp"
    security_groups = [aws_security_group.gateway_sg.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "accounting-quickbooks-sg" }
}
