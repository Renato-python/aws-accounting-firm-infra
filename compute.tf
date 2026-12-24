data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023*-x86_64"]
  }
}

# Busca automaticamente a Golden AMI mais recente com o QuickBooks Enterprise 24 pré-instalado
data "aws_ami" "golden_quickbooks" {
  most_recent = true
  owners      = ["self"]

  filter {
    name   = "name"
    values = ["golden-windows2022-quickbooks24-*"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

resource "aws_kms_key" "fiscal_kms" {
  description             = "Chave KMS para volumes EBS do QuickBooks e Dados Fiscais"
  deletion_window_in_days = 7
  enable_key_rotation     = true

  tags = { Name = "accounting-fiscal-kms" }
}

# IAM Role para permitir que o GitHub Actions / AWS SSM gerencie a instância sem abrir portas
resource "aws_iam_role" "windows_ssm_role" {
  name = "accounting-windows-ssm-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy_attachment" "ssm_core" {
  role       = aws_iam_role.windows_ssm_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy_attachment" "s3_read_installers" {
  role       = aws_iam_role.windows_ssm_role.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonS3ReadOnlyAccess"
}

resource "aws_iam_instance_profile" "windows_profile" {
  name = "accounting-windows-profile"
  role = aws_iam_role.windows_ssm_role.name
}

# EC2 1: VPN (OpenVPN 1194/UDP) & SFTP Gateway (Amazon Linux 2023)
resource "aws_instance" "vpn_sftp_gateway" {
  ami                    = data.aws_ami.al2023.id
  instance_type          = "t3.micro"
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.gateway_sg.id]
  key_name               = var.key_pair_name
  source_dest_check      = false

  root_block_device {
    volume_size = 20
    volume_type = "gp3"
    encrypted   = true
    kms_key_id  = aws_kms_key.fiscal_kms.arn
  }

  user_data = <<-EOF
              #!/bin/bash
              set -e
              dnf update -y
              dnf install -y openvpn easy-rsa iptables-services

              # Ativar IP Forwarding e NAT para a VPN acessar a subnet privada 10.0.2.0/24
              echo "net.ipv4.ip_forward = 1" >> /etc/sysctl.conf
              sysctl -p
              IFACE=$(ip route | grep default | awk '{print $5}')
              iptables -t nat -A POSTROUTING -s 10.8.0.0/24 -o $IFACE -j MASQUERADE
              service iptables save
              systemctl enable iptables

              # Configurar SFTP Chroot para clientes externos na porta 22
              mkdir -p /sftp/clientes/notas_fiscais
              useradd -m -d /sftp/clientes -s /usr/sbin/nologin cliente_fiscal
              echo "cliente_fiscal:${var.sftp_password}" | chpasswd
              chown root:root /sftp/clientes && chmod 755 /sftp/clientes
              chown cliente_fiscal:cliente_fiscal /sftp/clientes/notas_fiscais

              cat << 'SSHEOF' >> /etc/ssh/sshd_config
              Match User cliente_fiscal
                  ChrootDirectory /sftp/clientes
                  ForceCommand internal-sftp
                  PasswordAuthentication yes
                  PermitTunnel no
                  AllowAgentForwarding no
                  AllowTcpForwarding no
                  X11Forwarding no
              SSHEOF
              systemctl restart sshd

              # Gerar PKI e configuração OpenVPN (1194/UDP)
              mkdir -p /etc/openvpn/easy-rsa
              cp -r /usr/share/easy-rsa/3/* /etc/openvpn/easy-rsa/
              cd /etc/openvpn/easy-rsa
              ./easyrsa --batch init-pki
              ./easyrsa --batch build-ca nopass
              ./easyrsa --batch gen-dh
              ./easyrsa --batch build-server-full server nopass
              ./easyrsa --batch build-client-full contador1 nopass
              openvpn --genkey secret /etc/openvpn/server/ta.key

              cp pki/ca.crt pki/dh.pem pki/issued/server.crt pki/private/server.key /etc/openvpn/server/

              cat << 'VPNEOF' > /etc/openvpn/server/server.conf
              port 1194
              proto udp
              dev tun
              ca ca.crt
              cert server.crt
              key server.key
              dh dh.pem
              tls-auth ta.key 0
              server 10.8.0.0 255.255.255.0
              push "route 10.0.2.0 255.255.255.0"
              keepalive 10 120
              cipher AES-256-GCM
              persist-key
              persist-tun
              verb 3
              VPNEOF

              systemctl enable --now openvpn-server@server

              # Gerar arquivo pronto do cliente (/home/ec2-user/contador1.ovpn)
              PUBLIC_IP=$(curl -s http://169.254.169)
              cat << CLIENTEOF > /home/ec2-user/contador1.ovpn
              client
              dev tun
              proto udp
              remote $PUBLIC_IP 1194
              resolv-retry infinite
              nobind
              persist-key
              persist-tun
              remote-cert-tls server
              cipher AES-256-GCM
              key-direction 1
              <ca>
              $(cat /etc/openvpn/server/ca.crt)
              </ca>
              <cert>
              $(cat /etc/openvpn/easy-rsa/pki/issued/contador1.crt)
              </cert>
              <key>
              $(cat /etc/openvpn/easy-rsa/pki/private/contador1.key)
              </key>
              <tls-auth>
              $(cat /etc/openvpn/server/ta.key)
              </tls-auth>
              CLIENTEOF
              chown ec2-user:ec2-user /home/ec2-user/contador1.ovpn
              EOF

  tags = { Name = "EC2-VPN-SFTP-Gateway" }
}

resource "aws_eip" "gateway_eip" {
  instance = aws_instance.vpn_sftp_gateway.id
  domain   = "vpc"
  tags     = { Name = "accounting-gateway-eip" }
}

# EC2 2: QuickBooks & File Server (Golden AMI - Sem IP Público)
resource "aws_instance" "quickbooks_server" {
  ami                         = data.aws_ami.golden_quickbooks.id
  instance_type               = "t3.medium"
  subnet_id                   = aws_subnet.private.id
  associate_public_ip_address = false
  vpc_security_group_ids      = [aws_security_group.quickbooks_sg.id]
  iam_instance_profile        = aws_iam_instance_profile.windows_profile.name
  key_name                    = var.key_pair_name

  root_block_device {
    volume_size = 50
    volume_type = "gp3"
    encrypted   = true
    kms_key_id  = aws_kms_key.fiscal_kms.arn
  }

  user_data = <<-EOF
              <powershell>
              # 1. Criar usuário contador1 para RDP/RemoteApp
              $Password = ConvertTo-SecureString "${var.windows_user_password}" -AsPlainText -Force
              if (-not (Get-LocalUser -Name "contador1" -ErrorAction SilentlyContinue)) {
                  New-LocalUser -Name "contador1" -Password $Password -FullName "Contador Escritorio" -PasswordNeverExpires
                  Add-LocalGroupMember -Group "Remote Desktop Users" -Member "contador1"
              }

              # 2. Habilitar RDP e RemoteApp em Workgroup
              Set-ItemProperty -Path 'HKLM:\System\CurrentControlSet\Control\Terminal Server' -Name "fDenyTSConnections" -Value 0
              Enable-NetFirewallRule -DisplayGroup "Remote Desktop"
              Set-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Terminal Server\TSAppAllowList' -Name "fDisabledAllowList" -Value 1

              # 3. Inicializar e formatar o disco EBS de 100GB como Drive D: (DadosFiscais)
              Start-Sleep -Seconds 15
              $Disk = Get-Disk | Where-Object PartitionStyle -Eq 'RAW' | Select-Object -First 1
              if ($Disk) {
                  $Disk | Initialize-Disk -PartitionStyle GPT -PassThru |
                  New-Partition -AssignDriveLetter -UseMaximumSize |
                  Format-Volume -FileSystem NTFS -NewFileSystemLabel "DadosFiscais" -Confirm:$false
              }
              New-Item -Path "D:\QuickBooks_CompanyFiles" -ItemType Directory -Force
              New-Item -Path "C:\Installers" -ItemType Directory -Force
              </powershell>
              EOF

  tags = {
    Name   = "EC2-QuickBooks-FileServer"
    Backup = "Daily-7Years"
  }
}

# Volume EBS Criptografado (KMS): Dados Fiscais & QuickBooks
resource "aws_ebs_volume" "fiscal_data" {
  availability_zone = "${var.aws_region}a"
  size              = 100
  type              = "gp3"
  encrypted         = true
  kms_key_id        = aws_kms_key.fiscal_kms.arn

  tags = {
    Name   = "EBS-Dados-Fiscais-QuickBooks"
    Backup = "Daily-7Years"
  }
}

resource "aws_volume_attachment" "fiscal_data_attach" {
  device_name = "/dev/sdf"
  volume_id   = aws_ebs_volume.fiscal_data.id
  instance_id = aws_instance.quickbooks_server.id
}

# Documento SSM para reinstalação ou atualização automatizada do QuickBooks
resource "aws_ssm_document" "install_quickbooks" {
  name          = "Install-QuickBooks-Enterprise-24"
  document_type = "Command"

  content = jsonencode({
    schemaVersion = "2.2"
    description   = "Instalação silenciosa do QuickBooks Enterprise 24 Trial"
    mainSteps = [
      {
        action = "aws:runPowerShellScript"
        name   = "installQuickBooks"
        inputs = {
          timeoutSeconds = "3600"
          runCommand     = split("\n", replace(file("${path.module}/scripts/install-quickbooks.ps1"), "\r\n", "\n"))
        }
      }
    ]
  })
}


