#!/usr/bin/env bash
# GCP VM(Ubuntu 22.04) 초기 설정: Java 21 + MySQL + systemd 서비스
# 사용법: sudo bash setup-vm.sh
set -euo pipefail

if [[ $EUID -ne 0 ]]; then echo "sudo 로 실행하세요"; exit 1; fi

APP_DIR=/opt/nadok
UPLOAD_DIR=$APP_DIR/uploads/profiles
DB_NAME=nadok
DB_USER=nadok

read -rsp "MySQL 에서 사용할 ${DB_USER} 계정 비밀번호 입력: " DB_PASS; echo

echo "==> 패키지 설치"
apt-get update -q
DEBIAN_FRONTEND=noninteractive apt-get install -y -q openjdk-21-jre-headless mysql-server curl

echo "==> 스왑 2GB (e2-micro 1GB RAM 보완)"
if ! swapon --show | grep -q /swapfile; then
  fallocate -l 2G /swapfile && chmod 600 /swapfile && mkswap /swapfile >/dev/null && swapon /swapfile
  grep -q '/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

echo "==> MySQL 저메모리 설정"
cat > /etc/mysql/mysql.conf.d/zz-lowmem.cnf <<'CNF'
[mysqld]
performance_schema = OFF
innodb_buffer_pool_size = 64M
innodb_log_buffer_size = 4M
key_buffer_size = 4M
tmp_table_size = 8M
max_heap_table_size = 8M
max_connections = 30
CNF

echo "==> MySQL 데이터베이스/계정 생성"
systemctl enable mysql && systemctl restart mysql
mysql <<SQL
CREATE DATABASE IF NOT EXISTS ${DB_NAME} CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';
ALTER USER '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';
GRANT ALL PRIVILEGES ON ${DB_NAME}.* TO '${DB_USER}'@'localhost';
FLUSH PRIVILEGES;
SQL

echo "==> 디렉터리 생성"
useradd -r -s /usr/sbin/nologin nadok 2>/dev/null || true
mkdir -p "$UPLOAD_DIR"
chown -R nadok:nadok "$APP_DIR"

echo "==> 환경변수 파일 생성: $APP_DIR/nadok.env"
if [[ ! -f $APP_DIR/nadok.env ]]; then
cat > "$APP_DIR/nadok.env" <<ENV
DB_URL=jdbc:mysql://localhost:3306/${DB_NAME}?serverTimezone=Asia/Seoul&characterEncoding=UTF-8
DB_ID=${DB_USER}
DB_PW=${DB_PASS}
UPLOAD_DIR=${UPLOAD_DIR}/
# 아래 3개는 반드시 채워야 합니다
GEMINI_API_KEY=
GROP_API_KEY=
ALADIN_API_KEY=
# 최초 기동(스키마 생성) 후 주석 해제
#SPRING_PROFILES_ACTIVE=prod
ENV
chmod 600 "$APP_DIR/nadok.env"; chown nadok:nadok "$APP_DIR/nadok.env"
fi

echo "==> systemd 서비스 등록"
cat > /etc/systemd/system/nadok.service <<'UNIT'
[Unit]
Description=NADOK Spring Boot backend
After=network.target mysql.service
Requires=mysql.service

[Service]
User=nadok
WorkingDirectory=/opt/nadok
EnvironmentFile=/opt/nadok/nadok.env
ExecStart=/usr/bin/java -Xms64m -Xmx320m -XX:+UseSerialGC -XX:MaxMetaspaceSize=128m -Xss512k -jar /opt/nadok/app.jar
Restart=always
RestartSec=10
SuccessExitStatus=143

[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable nadok

echo
echo "완료. 다음 단계:"
echo "  1) sudo nano $APP_DIR/nadok.env  → API 키 3개 입력"
echo "  2) 로컬 PC에서 bash deploy/deploy.sh <VM_NAME> <ZONE> 로 jar 배포"
