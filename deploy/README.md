# GCP Compute Engine 배포 가이드

단일 VM(e2-micro)에 **Java 21 + MySQL + Spring Boot jar(systemd)** 로 운영하는 구성입니다.
기존 AWS EC2 구성과 동일하므로 코드 변경 없이 그대로 옮길 수 있습니다.

## 0. GCP 콘솔에서 준비 (1회)

1. 프로젝트 생성 → **Compute Engine API** 활성화
2. VM 인스턴스 생성
   - 리전: `us-central1` / `us-west1` / `us-east1` 중 하나 (무료 티어). 서울(`asia-northeast3`)은 유료(월 약 $7)
   - 머신: `e2-micro`, 부팅 디스크: **Ubuntu 22.04 LTS**, 표준 영구 디스크 30GB
   - 방화벽: "HTTP 트래픽 허용" 체크
3. **VPC 네트워크 → 방화벽** 에서 규칙 추가: 이름 `allow-8080`, 대상 모든 인스턴스, 소스 `0.0.0.0/0`, 프로토콜 `tcp:8080`
4. **VPC 네트워크 → IP 주소** 에서 VM의 외부 IP를 **고정(static)** 으로 승격 (재시작 시 IP 변경 방지)
5. 콘솔의 **SSH** 버튼으로 VM 접속 확인

## 1. VM 초기 설정 (VM 안에서 1회)

```bash
curl -fsSL https://raw.githubusercontent.com/Boogieton-nadok/Backend/main/deploy/setup-vm.sh -o setup-vm.sh
sudo bash setup-vm.sh
```

스크립트가 하는 일: 스왑 2GB 생성, Java 21 + MySQL 설치(저메모리 설정), DB `nadok` 과 계정 생성, `/opt/nadok` 디렉터리와 업로드 폴더 생성, systemd 서비스 등록(JVM 힙 320MB).

> e2-micro 는 RAM 이 1GB 라 스왑과 메모리 제한 없이 띄우면 MySQL 과 Java 가 메모리를 다투다 VM 전체가 멈춥니다. 스크립트가 이를 자동으로 처리합니다.
실행 중 **DB 비밀번호**를 물어보며, 완료 후 `/opt/nadok/nadok.env` 를 열어 API 키를 채워야 합니다.

```bash
sudo nano /opt/nadok/nadok.env     # GEMINI_API_KEY, GROP_API_KEY, ALADIN_API_KEY 입력
```

## 2. 배포 (로컬 PC에서, 코드가 바뀔 때마다)

```bash
# gcloud CLI 로그인이 되어 있어야 합니다: gcloud auth login && gcloud config set project <PROJECT_ID>
bash deploy/deploy.sh <VM_NAME> <ZONE>
# 예) bash deploy/deploy.sh nadok-server us-central1-a
```

`./gradlew bootJar` → jar 를 VM 으로 복사 → 서비스 재시작 → `/actuator/health` 확인까지 자동으로 수행합니다.
첫 기동은 스키마 생성 때문에 약 5분, 이후 재시작은 약 1.5분 걸립니다.

> Windows 에서 gcloud 가 `Cloud SDK` 경로의 공백 때문에 실패하면 PowerShell 에서 `$env:Path = "$env:LOCALAPPDATA\Google\Cloud SDK\google-cloud-sdkin;$env:Path"` 를 먼저 실행하세요.

## 3. 프론트(Vercel) 연결

Vercel 프로젝트 → Settings → Environment Variables (Production):

| 변수 | 값 |
|---|---|
| `API_PROXY_TARGET` | `http://<VM_외부_IP>:8080/api` |
| `UPLOADS_PROXY_TARGET` | `http://<VM_외부_IP>:8080/uploads` |

저장 후 프론트 저장소에서 `vercel --prod` 로 재배포하면 연결됩니다.
(브라우저는 Vercel 프록시를 통해 same-origin 으로 호출하므로 HTTP 여도 Mixed Content 문제가 없습니다.)

## 4. 운영 명령 (VM 안에서)

```bash
sudo systemctl status nadok          # 상태
sudo journalctl -u nadok -f          # 실시간 로그
sudo systemctl restart nadok         # 재시작
curl localhost:8080/actuator/health  # 헬스체크 → {"status":"UP"}
```

## 5. 최초 기동 후 prod 프로파일 전환 (선택)

첫 기동은 기본 프로파일(`ddl-auto=update`)로 스키마와 캐릭터 시드 데이터를 자동 생성합니다.
이후 `/opt/nadok/nadok.env` 의 `SPRING_PROFILES_ACTIVE=prod` 주석을 풀고 재시작하면
`ddl-auto=validate`, SQL 로그 비활성화 등 운영 설정이 적용됩니다.

## 기존 EC2 데이터 이전 (접근 가능한 경우)

```bash
# EC2 에서
mysqldump -u <id> -p nadok > nadok.sql
# GCP VM 으로 복사 후
mysql -u nadok -p nadok < nadok.sql
# 프로필 이미지: /home/ubuntu/nadok/uploads/profiles/* → /opt/nadok/uploads/profiles/
```
