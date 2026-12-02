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
- 최초 APK 설치를 확인한 뒤에만 Actions Variable `KIOSK_RELEASE_VERSION`을 설치 버전(예: `1.2.0+8`)으로 설정합니다. 이후 배포 대상 변경이 `main`에 들어오면 테스트 통과 후 해당 버전의 `stable`에 Dart 패치를 게시합니다. 앱은 시작할 때 패치를 받고 다음 실행에 적용합니다.
- 네이티브 코드, 에셋, Flutter 버전 변경은 새 버전의 APK를 수동으로 배포해야 합니다. 설치 확인 후 `KIOSK_RELEASE_VERSION`을 새 버전으로 갱신합니다.
- 학생증 입력 화면 우측 하단에 `1.2.0+8 f2`가 표시됩니다. `1.2.0+8`은 Android 릴리즈 버전이고, `f2`는 패치 식별자입니다.
- 로컬 릴리즈 빌드에는 `ANDROID_KEYSTORE_PATH`, `ANDROID_STORE_PASSWORD`, `ANDROID_KEY_PASSWORD`, `ANDROID_KEY_ALIAS` 환경 변수가 필요합니다.

## API 연동

**Base URL**: `--dart-define=API_HOST` 로 주입
**인증 방식**: 로그인 시 발급된 `KIOSK_TOKEN` → `Authorization: Bearer <token>` 헤더

회원 주문의 상태 조회·SSE·취소에는 회원 JWT를 전달합니다. 비회원 주문은 생성 응답의 `guest_order_token`을 해당 결제 흐름의 메모리에만 보관하고, 후속 요청의 `X-Order-Token`으로 전달합니다. 구버전 백엔드가 토큰을 반환하지 않으면 이 헤더를 생략합니다. 주문 생성·취소에는 `X-Kiosk-Id`를 계속 전달합니다.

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

앱은 미확정 주문 ID만 기기에 저장하고, 비회원 토큰은 저장하지 않습니다. 재시작 후 결제를 시도하면 새 주문을 생성하는 대신 이전 주문을 확인합니다. 주문 소유자가 로그인해 있고 백엔드가 해당 주문의 최종 상태를 반환한 경우에만 앱이 잠금을 해제합니다. 확인할 수 없으면 **이전 주문 확인 필요** 화면에 주문 ID를 표시하며, **닫기**를 눌러도 결제는 잠겨 있습니다.

비회원 주문은 재시작 후 토큰을 복구할 수 없어 앱에서 잠금을 해제할 수 없습니다. 운영자는 표시된 주문 ID로 백엔드의 최종 상태를 확인한 뒤에만, 고객이 접근할 수 없는 기기 관리 절차로 앱 데이터를 초기화하고 키오스크 설정을 복원하세요. 이미 결제된 거래를 다시 결제하지 마세요.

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
