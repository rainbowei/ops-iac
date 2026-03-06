#!/bin/bash

# 设置Terraform版本
TF_VERSION="1.8.5"
ZIP_FILE="terraform_${TF_VERSION}_linux_amd64.zip"

# 检查并安装必要工具
echo "检查系统工具..."
for cmd in wget unzip; do
    if ! command -v $cmd >/dev/null 2>&1; then
        echo "安装 $cmd..."
        apt-get update && apt-get install -y $cmd
    fi
done

# 下载和解压Terraform
echo "下载 Terraform v${TF_VERSION}..."
wget -q "https://releases.hashicorp.com/terraform/${TF_VERSION}/${ZIP_FILE}"

echo "解压文件..."
unzip -q "$ZIP_FILE"

echo "安装到系统路径..."
chmod +x terraform
mv terraform /usr/local/bin/

# 清理
rm -f "$ZIP_FILE"

# 验证
echo "验证安装:"
terraform version
