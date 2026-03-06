# 下载最新版
wget https://releases.hashicorp.com/terraform/$(curl -s https://api.github.com/repos/hashicorp/terraform/releases/latest | grep tag_name | cut -d '"' -f 4 | sed 's/v//')/terraform_$(curl -s https://api.github.com/repos/hashicorp/terraform/releases/latest | grep tag_name | cut -d '"' -f 4 | sed 's/v//')_linux_amd64.zip

# 解压
unzip terraform_*_linux_amd64.zip

# 安装
sudo mv terraform /usr/local/bin/
rm terraform_*_linux_amd64.zip

# 验证
terraform --version
