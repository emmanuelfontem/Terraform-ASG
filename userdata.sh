#!/bin/bash
set -euxo pipefail

dnf update -y
dnf install -y nginx

cat > /usr/share/nginx/html/index.html <<EOF
<h1>Hello from Terraform</h1>
<p>Server Port: ${server_port}</p>
EOF

systemctl enable nginx
systemctl start nginx


