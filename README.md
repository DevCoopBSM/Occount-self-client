# Occount Self Client

셀프 카운터 애플리케이션을 위한 Flutter 프로젝트입니다.

## 개요

`occount_self`는 사용자가 셀프 서비스 방식으로 상품을 스캔하고 결제할 수 있도록 설계된 Flutter 애플리케이션입니다. 바코드 스캔, 상품 관리, 결제 처리, 사용자 인증 기능을 포함하고 있습니다.

## 주요 기능

- **바코드 스캔**: 바코드를 스캔하여 장바구니에 상품을 추가합니다.
- **상품 관리**: 장바구니 상품 관리, 바코드 없는 상품 직접 선택 지원.
- **전체 상품 검색**: 결제 화면에서 `전체 상품`을 열고 상품명 일부를 입력하면 선택한 카테고리의 목록에서 검색합니다. 검색어를 지우면 해당 카테고리의 목록으로 돌아갑니다.
- 상품명 검색창을 누르면 현재 상품창 위에 자판 모달이 뜹니다. 입력 중에는 뒤의 상품을 선택할 수 없습니다. 엔터 또는 회색 배경을 누르면 같은 상품창으로 돌아오며, 검색어가 그대로라면 스크롤 위치도 유지됩니다.
- 회원은 `전체 상품` 옆의 `팀 기능` 버튼에서 준비 중 안내를 볼 수 있습니다.
- **결제 처리**: 포인트 단독(`PAYMENT`) 및 포인트+카드 혼합(`MIXED`) 결제 지원.
- 회원이 `결제`를 누르면 결제 계정에 로그인한 회원 이름이 표시됩니다. 보유 잔액과 결제 금액을 확인하고 `결제하기`로 주문을 시작하거나 `취소`로 장바구니에 돌아갑니다.
- 회원 정보 조회가 끝나기 전에는 결제를 확정할 수 없습니다. 조회가 완료되면 열린 창에 회원 이름과 최신 잔액 기준 금액이 표시됩니다.
- 조회 실패 시 `다시 시도`로 회원 정보를 다시 불러오거나 `취소`로 장바구니에 돌아갈 수 있습니다.
- **사용자 인증**: 바코드 + PIN 기반 KIOSK_TOKEN 인증.
- **회원 전용 키오스크**: 키오스크 ID 설정 화면에서 `회원 전용`을 켜면 회원 로그인만 허용합니다. 끄면 학생증 스캔 화면 좌측 하단에서 비회원으로 전환할 수 있고, 비회원 결제 화면의 같은 버튼으로 회원 모드에 돌아갈 수 있습니다. `비회원 모드로 시작` 설정도 다시 사용할 수 있습니다.

## 시작하기

### 환경 변수 설정

API 서버 주소는 `--dart-define`으로 주입합니다. **하드코딩 금지.**

```bash
# 개발 실행
flutter run --dart-define=API_HOST=http://YOUR_SERVER_IP/api/v3

# 릴리즈 빌드
flutter build apk --dart-define=API_HOST=http://YOUR_SERVER_IP/api/v3
```

| 변수 | 설명 | 필수 |
|------|------|------|
| `API_HOST` | API 서버 Base URL (예: `http://192.168.1.100/api/v3`) | 

### 의존성 설치 및 실행

```bash
git clone <repository-url>
cd occount_self
flutter pub get
flutter run --dart-define=API_HOST=http://YOUR_SERVER_IP/api/v3
```

## Android 키오스크 배포

- GitHub Actions의 `Kiosk CI/CD`를 `main`에서 수동 실행하면 Shorebird Android 릴리즈를 생성하고 `kiosk-shorebird-release` 아티팩트에 APK를 올립니다. 최초 APK는 기기에 수동 설치합니다.
- Actions Secrets: `SHOREBIRD_TOKEN`, `ANDROID_KEYSTORE_BASE64`, `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS`. Actions Variable: `KIOSK_API_HOST`. 키스토어와 비밀번호는 저장소에 커밋하지 않습니다.
- `main`에 Dart 변경을 병합하면 `pubspec.yaml`의 버전을 대상으로 Shorebird `stable` 패치를 게시합니다. MDM 자동 배포가 켜져 있으면 그 버전이 `Managed Launcher`에 설치 대상으로 지정된 경우에만 게시합니다. `KIOSK_RELEASE_VERSION`은 사용하지 않습니다. 앱은 시작할 때 패치를 받고 다음 실행에 적용합니다.
- Headwind 자동 배포를 쓰려면 내부망 전용 Linux self-hosted 러너에 `kiosk-mdm` 라벨을 붙이고 `bash`, `curl`, `jq`, `openssl`, `xxd`를 준비합니다. 신뢰할 수 있는 HTTPS 콘솔 주소와 앱·설정 ID를 `KIOSK_MDM_URL`, `KIOSK_MDM_APP_ID`, `KIOSK_MDM_CONFIG_ID`에, 전용 배포 계정은 Secrets `KIOSK_MDM_LOGIN`, `KIOSK_MDM_PASSWORD`에 설정합니다.
  러너가 Headwind와 같은 서버에서 실행되면 `KIOSK_MDM_URL=http://127.0.0.1:8080`을 사용합니다. 이 주소는 프록시를 거치지 않으며 별도의 Caddy나 CA 인증서가 필요하지 않습니다. 다른 주소는 HTTPS만 허용합니다.
- `Managed Launcher`에 배포 대상 기기만 있는지 확인하고 Occount Kiosk의 **Run after installation**을 켭니다. `KIOSK_MDM_ENABLED=true`를 설정한 뒤 빌드 번호를 올리는 PR을 병합하면 서명 APK가 `Managed Launcher`에 지정됩니다. 이 성공은 서버 설정 반영을 의미하며, 기기 설치와 앱 재실행은 별도로 확인합니다.
- 서명 APK가 이미 만들어졌지만 Headwind 배정 작업을 다시 시작해야 하면, `Actions → Kiosk CI/CD → Run workflow`에서 브랜치 `main`, `action=publish-mdm`, `source_run_id=<APK를 만든 실행 ID>`로 실행합니다. 현재 `main` 버전과 일치하는 APK를 사용하며 Shorebird 릴리스는 다시 만들지 않습니다. Headwind에 같은 빌드가 이미 등록됐으면 `Versions`에서 상태를 먼저 확인합니다.
- 네이티브 코드·에셋·Flutter 변경에는 새 APK가 필요합니다. 빌드 11부터는 릴리스와 패치에 전체 Material 아이콘 폰트를 사용합니다. MDM 자동 배포를 사용하지 않으면 수동 릴리스와 설치 경로가 유지됩니다.
- 학생증 바코드 입력 화면 우측 하단에는 릴리스 버전과 패치 표기를 함께 표시합니다(현재 `1.2.3+11 f0`).
- 로컬 릴리즈 빌드에는 `ANDROID_KEYSTORE_PATH`, `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS` 환경 변수가 필요합니다.

## API 연동

**Base URL**: `--dart-define=API_HOST` 로 주입
**인증 방식**: 로그인 시 발급된 `KIOSK_TOKEN` → `Authorization: Bearer <token>` 헤더

회원 주문의 상태 조회·SSE·취소에는 회원 JWT를 전달합니다. 비회원 주문은 생성 응답의 `guest_order_token`을 후속 요청의 `X-Order-Token`으로 전달합니다. 구버전 백엔드가 토큰을 반환하지 않으면 이 헤더를 생략합니다. 주문 생성·취소에는 `X-Kiosk-Id`를 계속 전달합니다.

### 주요 흐름

```
1. POST /auth/kiosk/login         → 응답 헤더 Authorization에서 토큰 추출
2. GET  /users/pre-order-info     → 사용자 이름 조회
3. GET  /wallet/point             → 보유 포인트 조회
4. GET  /items/{barcode}          → 바코드 상품 조회 (path param)
5. POST /orders                   → 주문 생성 및 비동기 결제 시작
6. GET  /orders/{orderId}/stream  → SSE로 결제 결과 확인 (실패 시 상태 조회 폴링)
```

SSE와 폴링이 모두 실패하면 **주문 상태 다시 확인**으로 같은 주문을 조회합니다. 통신 오류로 취소 접수 여부가 불명확하면 **취소 다시 확인**을 누르세요. 이미 취소가 접수되었거나 주문이 최종 상태라면 취소를 다시 보내지 않습니다.

앱은 미확정 주문 ID를 기기에 저장하고, 비회원 토큰은 주문 ID와 함께 Android 보안 저장소에 보관합니다. 앱을 다시 켜면 저장된 비회원 주문을 조회합니다. 완료·실패·취소가 확인되면 해당 주문의 복구 기록만 삭제하고 키오스크 설정은 유지합니다. 결과가 미확정이면 **주문 상태 다시 확인**으로 같은 주문만 조회합니다. 조회 실패, 타임아웃, 보상 실패로는 잠금을 풀지 않습니다.

이전 버전에서 생성되어 토큰을 잃은 비회원 주문은 자동 복구할 수 없습니다. 운영자가 표시된 주문 ID로 백엔드 주문과 카드 승인·취소 내역을 대조해야 합니다. 이미 결제된 거래를 다시 결제하지 마세요. 보안 저장소가 추가된 버전은 Shorebird 패치가 아닌 새 APK 설치가 필요합니다.

### 운영자 절차: 타임아웃·보상 실패 주문

1. **이전 주문 확인 필요** 창에서 주문 ID와 마지막으로 확인된 상태를 기록하고, 설정 화면에서 키오스크 ID를 확인합니다. 해당 거래를 다시 결제하거나 앱 데이터를 삭제하지 않습니다.
2. 주문 ID로 백엔드 주문과 결제 원장, 카드 승인·취소 내역을 대조합니다. `TIMED_OUT`은 미결제로 간주하지 않고, `COMPENSATION_FAILED`는 환불·복원이 완료된 것으로 간주하지 않습니다. 결과가 확정되지 않았거나 보상이 남아 있으면 주문 ID, 키오스크 ID, 확인한 내역을 백엔드 운영 담당자에게 전달합니다.
3. 담당자가 같은 주문의 정산·보상 결과를 확인하고, 주문 상태 조회에서 `COMPLETED`, `CANCELLED`, `FAILED` 중 실제 결과에 해당하는 상태가 반환되는 것을 확인한 뒤 키오스크에서 **주문 상태 다시 확인**을 누릅니다. 앱은 해당 주문의 복구 기록만 지우고 `kiosk_id`와 모드 설정은 유지합니다. `COMPLETED`면 같은 거래를 다시 결제하지 않습니다.
4. 회원 전용 기기에서 로그인한 회원에게 **이전 주문 확인 필요** 창이 뜨면 거래 내역을 확인한 뒤 **잠금 해제**를 눌러 해당 주문의 기기 잠금만 지울 수 있습니다. 이 버튼은 주문을 생성·취소·환불하지 않습니다. 이미 승인된 거래를 다시 결제하지 마세요.
   잠금 삭제에 실패하면 기존 미확정 주문 ID를 유지하며, 그 사이 새 주문 ID가 저장됐다면 덮어쓰지 않습니다.

### 결제 타입 결정

| 조건 | 타입 |
|------|------|
| 포인트 ≥ 총액 | `PAYMENT` (포인트 단독) |
| 포인트 < 총액 | `MIXED` (포인트 + 카드) |

## 프로젝트 구조

```
lib/
├── api/            # HTTP 클라이언트, 설정, 엔드포인트
├── Dto/            # Data Transfer Objects
├── exception/      # 커스텀 예외 클래스
├── models/         # 도메인 모델 (fromJson/toJson)
├── provider/       # 상태 관리 (Provider 패턴)
├── services/       # 비즈니스 로직 & API 호출
├── ui/             # UI 컴포넌트
└── utils/          # 유틸리티 (API 키 생성 등)
```
