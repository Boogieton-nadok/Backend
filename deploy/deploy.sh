#!/usr/bin/env bash
# 로컬에서 빌드 → GCP VM 으로 jar 복사 → 서비스 재시작 → 헬스체크
# 사용법: bash deploy/deploy.sh <VM_NAME> <ZONE>
set -euo pipefail

VM=${1:?VM_NAME 필요 (예: nadok-server)}
ZONE=${2:?ZONE 필요 (예: us-central1-a)}
cd "$(dirname "$0")/.."

echo "==> 빌드"
./gradlew bootJar -q
JAR=$(ls build/libs/*.jar | grep -v plain | head -1)
echo "    $JAR"

echo "==> 업로드"
gcloud compute scp "$JAR" "$VM:/tmp/app.jar" --zone "$ZONE"

echo "==> 교체 및 재시작"
gcloud compute ssh "$VM" --zone "$ZONE" --command \
  "sudo mv /tmp/app.jar /opt/nadok/app.jar && sudo chown nadok:nadok /opt/nadok/app.jar && sudo systemctl restart nadok"

echo "==> 헬스체크 (최대 90초 대기)"
for i in $(seq 1 18); do
  sleep 5
  if gcloud compute ssh "$VM" --zone "$ZONE" --command "curl -sf localhost:8080/actuator/health" 2>/dev/null | grep -q UP; then
    echo "OK: 서버 정상 기동"
    exit 0
  fi
done
echo "헬스체크 실패. 로그 확인: gcloud compute ssh $VM --zone $ZONE -- sudo journalctl -u nadok -n 100"
exit 1
